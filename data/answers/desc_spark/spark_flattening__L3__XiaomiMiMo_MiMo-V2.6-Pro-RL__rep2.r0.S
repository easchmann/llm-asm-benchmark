/*
 * void spark_flattening(long n, const double *q, double *flat);
 *
 * x86-64, System V AMD64 ABI, GNU assembler, AT&T syntax (SSE2 only).
 *
 * Memory layout of q:
 *   cell i (i = -3 .. n+2) occupies q bytes [56*(i+3), 56*(i+3)+55],
 *   7 doubles per cell: ux @ +8, pressure @ +32, gamma @ +40 (from cell base).
 *
 * For j = i-1, i, i+1:
 *   d    = |P(j+1) - P(j-1)|
 *   den  = max(|P(j+2) - P(j-2)|, 1e-99)
 *   beta = d / den
 *   z    = d / (GAMMA(j) * P(j))
 *   if (Ux(j+1) < Ux(j-1))
 *       v = max( clamp01( (0.85-beta) / (0.85-0.75) ),
 *                min(1, (0.75-z) / (0.75-0.25)) )
 *   else
 *       v = 1.0
 * flat[i] = min(v(j=i-1), v(j=i), v(j=i+1))
 *
 * The values v(j) are produced sequentially for j = -1, 0, 1, ..., n while
 * keeping the last three values in registers (the result of 1.0 is neutral
 * for the minimum).
 */

/* ------------------------------------------------------------------ *
 * COMPUTE cpreg, dst
 *   cpreg : register holding the address of cell j (q + 56*j + 168)
 *   dst   : xmm register that receives the flattening value of cell j
 *   clobbers: %rax, %xmm0 .. %xmm10
 * ------------------------------------------------------------------ */
        .macro  COMPUTE cpreg, dst

        /* ---- loads (offsets relative to the base of cell j) ----- */
        movsd   -80(\cpreg), %xmm0      /* P(j-2)  = [cp - 112 + 32] */
        movsd   -24(\cpreg), %xmm1      /* P(j-1)  */
        movsd    32(\cpreg), %xmm2      /* P(j)    */
        movsd    88(\cpreg), %xmm3      /* P(j+1)  */
        movsd   144(\cpreg), %xmm4      /* P(j+2)  */
        movsd    40(\cpreg), %xmm5      /* GAMMA(j)*/
        movsd   -48(\cpreg), %xmm6      /* Ux(j-1) */
        movsd    64(\cpreg), %xmm7      /* Ux(j+1) */

        /* ---- d and denominator ---- */
        movapd  %xmm3, %xmm8
        subsd   %xmm1, %xmm8            /* P(j+1) - P(j-1)          */
        andpd   .Labs(%rip), %xmm8      /* d                        */
        movapd  %xmm4, %xmm9
        subsd   %xmm0, %xmm9            /* P(j+2) - P(j-2)          */
        andpd   .Labs(%rip), %xmm9
        maxsd   .Ltiny(%rip), %xmm9     /* den = max(e, 1e-99)      */

        /* ---- beta and z ---- */
        movapd  %xmm8, %xmm10
        divsd   %xmm9, %xmm10           /* beta = d/den             */
        mulsd   %xmm2, %xmm5            /* GAMMA(j)*P(j)            */
        divsd   %xmm5, %xmm8            /* z = d/(GAMMA*P)          */

        /* ---- t1 = clamp01((0.85-beta)/(0.85-0.75)) ---- */
        movsd   .Lc85(%rip), %xmm9
        subsd   %xmm10, %xmm9           /* 0.85 - beta              */
        divsd   .Lc85m75(%rip), %xmm9   /* /(0.85-0.75)             */
        maxsd   .Lzero(%rip), %xmm9     /* clamp to 0               */
        minsd   .Lone(%rip), %xmm9      /* clamp to 1               */

        /* ---- t2 = min((0.75-z)/(0.75-0.25), 1) ---- */
        movsd   .Lc75(%rip), %xmm10
        subsd   %xmm8, %xmm10           /* 0.75 - z                 */
        divsd   .Lc75m25(%rip), %xmm10  /* /(0.75-0.25) = /0.5      */
        minsd   .Lone(%rip), %xmm10     /* cap at 1                 */

        /* ---- m = max(t1, t2); select m or 1.0 ---- */
        maxsd   %xmm10, %xmm9           /* m in %xmm9               */
        comisd  %xmm6, %xmm7            /* CF = (Ux(j+1) < Ux(j-1)) */
        sbb     %rax, %rax              /* mask = -CF  (0 / all 1s) */
        movq    %rax, %xmm8
        movapd  %xmm8, %xmm0
        andpd   %xmm8, %xmm9            /* m   &  mask              */
        andnpd  .Lone(%rip), %xmm0      /* 1.0 & ~mask              */
        orpd    %xmm0, %xmm9            /* exact select, no rounding*/
        movapd  %xmm9, \dst
        .endm

        .text
        .p2align 4
        .globl  spark_flattening
        .type   spark_flattening, @function

spark_flattening:
        /* rdi = n, rsi = q, rdx = flat */

        leaq    112(%rsi), %r8          /* cell pointer for j = -1  */
        COMPUTE %r8, %xmm12             /* v(j = -1)                */
        addq    $56, %r8
        COMPUTE %r8, %xmm13             /* v(j =  0)                */
        addq    $56, %r8

        movq    %rdi, %rcx              /* loop counter = n         */
        testq   %rcx, %rcx
        je      .Ldone

        .p2align 4
.Lloop:
        COMPUTE %r8, %xmm14             /* v(j), j = 1 .. n         */

        movapd  %xmm13, %xmm15
        minsd   %xmm14, %xmm15
        minsd   %xmm12, %xmm15          /* min(v(j-2),v(j-1),v(j))  */
        movsd   %xmm15, (%rdx)          /* flat[j-1]                */

        addq    $8, %rdx                /* next output cell         */
        addq    $56, %r8                /* next input cell          */
        movapd  %xmm13, %xmm12          /* roll the window          */
        movapd  %xmm14, %xmm13
        decq    %rcx
        jne     .Lloop

.Ldone:
        ret
        .size   spark_flattening, .-spark_flattening

/* ------------------------------------------------------------------ */
        .section .rodata
        .align 16
.Labs:  .quad   0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF   /* |x| mask  */
        .align 16
.Lone:  .quad   0x3FF0000000000000, 0x3FF0000000000000   /* 1.0       */
.Lzero: .quad   0x0000000000000000                        /* 0.0       */
.Ltiny: .double 1.0e-99                                  /* 1e-99     */
.Lc85:  .quad   0x3FEB333333333333                        /* 0.85      */
.Lc75:  .quad   0x3FE8000000000000                        /* 0.75      */
.Lc85m75:
        .quad   0x3FB9999999999998                        /* (0.85-0.75) */
.Lc75m25:
        .quad   0x3FE0000000000000                        /* (0.75-0.25) */
