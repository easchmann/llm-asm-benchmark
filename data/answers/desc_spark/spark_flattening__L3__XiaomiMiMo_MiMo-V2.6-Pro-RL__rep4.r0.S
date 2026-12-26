/*
 * spark_flattening
 *
 *   void spark_flattening(long n, const double *q, double *flat);
 *
 * GNU assembler (AT&T syntax), x86-64 System V, SSE2 (AVX-capable CPUs fine).
 * No library calls, no stack usage, only caller-saved registers are used.
 */

        .text
        .globl  spark_flattening
        .type   spark_flattening, @function

/*
 * q layout (7 doubles = 56 bytes per cell, cell c = -3 .. n+2):
 *   p[c]    = q + 56*(c+3) + 32   (pressure)
 *   vx[c]   = p[c] - 24           (x-velocity, field +8)
 *   gam[c]  = p[c] + 8            (gamma,      field +40)
 *
 * for j = -1 .. n:
 *   d    = |p[j+1] - p[j-1]|
 *   w    = max(|p[j+2] - p[j-2]|, 1e-99)
 *   beta = d / w
 *   z    = d / (gamma[j] * p[j])
 *   a    = clamp((0.85 - beta) / (0.85 - 0.75), 0, 1)
 *   b    = min((0.75 - z) / (0.75 - 0.25), 1)
 *   v[j] = (vx[j+1] < vx[j-1]) ? max(a, b) : 1
 *
 * flat[i] = min(v[i-1], v[i], v[i+1]),  i = 0 .. n-1
 *
 * Implementation: one sweep over j = -1 .. n (n+2 iterations); the running
 * window of the last three v[] values sits in xmm13/xmm14/xmm11 and every
 * iteration with j >= 1 writes flat[j-1].
 */

        .p2align 4
spark_flattening:
        leaq    144(%rsi), %rax         /* rax = &p[-1], start of sweep    */
        addq    $2, %rdi                /* iterations = n + 2              */
        xorl    %r8d, %r8d              /* values computed so far          */

        .p2align 4
.Lloop:
        incq    %r8

        /* ---- fetch the eight scalars needed for this j -------------- */
        movsd   -112(%rax), %xmm0       /* p[j-2]                         */
        movsd   -56(%rax), %xmm1        /* p[j-1]                         */
        movsd   0(%rax), %xmm2          /* p[j]                           */
        movsd   56(%rax), %xmm3         /* p[j+1]                         */
        movsd   112(%rax), %xmm4        /* p[j+2]                         */
        movsd   -80(%rax), %xmm5        /* vx[j-1]                        */
        movsd   32(%rax), %xmm6         /* vx[j+1]                        */
        movsd   8(%rax), %xmm7          /* gamma[j]                       */

        /* ---- d = |p[j+1]-p[j-1]| , w = max(|p[j+2]-p[j-2]|, 1e-99) -- */
        subsd   %xmm1, %xmm3
        andpd   .Labs(%rip), %xmm3      /* d                              */
        subsd   %xmm0, %xmm4
        andpd   .Labs(%rip), %xmm4
        maxsd   .Ltiny(%rip), %xmm4     /* w >= 1e-99                     */

        /* ---- beta = d / w ------------------------------------------ */
        movapd  %xmm3, %xmm8
        divsd   %xmm4, %xmm8            /* beta                           */

        /* ---- z = d / (gamma[j] * p[j]) ----------------------------- */
        mulsd   %xmm2, %xmm7            /* gamma[j]*p[j]                  */
        divsd   %xmm7, %xmm3            /* z                              */

        /* ---- a = clamp((0.85-beta)/(0.85-0.75), 0, 1) --------------- */
        movsd   .Lc85(%rip), %xmm9
        subsd   %xmm8, %xmm9            /* 0.85 - beta                    */
        divsd   .Lc8575(%rip), %xmm9    /*        / (0.85 - 0.75)         */
        maxsd   .Lzero(%rip), %xmm9     /* lower clamp                    */
        minsd   .Lone(%rip), %xmm9      /* upper clamp                    */

        /* ---- b = min((0.75-z)/(0.75-0.25), 1) ----------------------- */
        movsd   .Lc75(%rip), %xmm10
        subsd   %xmm3, %xmm10           /* 0.75 - z                       */
        divsd   .Lc7525(%rip), %xmm10   /*        / (0.75 - 0.25)         */
        minsd   .Lone(%rip), %xmm10     /* capped at 1                    */

        /* ---- v[j] = (vx[j+1] < vx[j-1]) ? max(a,b) : 1.0 ------------ */
        maxsd   %xmm9, %xmm10           /* max(a, b)                      */
        cmpltsd %xmm5, %xmm6            /* mask = (vx[j+1] < vx[j-1])     */
        movapd  %xmm10, %xmm11
        andpd   %xmm6, %xmm11           /* mask  & value                  */
        andnpd  .Lone(%rip), %xmm6      /* ~mask & 1.0                    */
        orpd    %xmm6, %xmm11           /* v[j] in xmm11                  */

        /* ---- flat[i] = min(v[j-2], v[j-1], v[j]) -------------------- */
        cmpq    $3, %r8
        jb      .Lnostore               /* first two j are warm-up only   */
        movapd  %xmm11, %xmm12
        minsd   %xmm13, %xmm12
        minsd   %xmm14, %xmm12
        movsd   %xmm12, (%rdx)
        addq    $8, %rdx
.Lnostore:
        movapd  %xmm14, %xmm13          /* window: v[j-2] <- v[j-1]       */
        movapd  %xmm11, %xmm14          /*          v[j-1] <- v[j]        */
        addq    $56, %rax               /* next cell (+7 doubles)         */
        decq    %rdi
        jnz     .Lloop

        ret
        .size   spark_flattening, .-spark_flattening

        .section .rodata
        .p2align 4
.Labs:
        .quad   0x7fffffffffffffff      /* clear the sign bit             */
        .quad   0
.Ltiny:
        .double 1.0e-99
        .quad   0
.Lone:
        .quad   0x3ff0000000000000      /* 1.0                            */
        .quad   0
.Lzero:
        .quad   0                       /* 0.0                            */
        .quad   0
.Lc85:
        .quad   0x3feb333333333333      /* 0.85                           */
        .quad   0
.Lc75:
        .quad   0x3fe8000000000000      /* 0.75                           */
        .quad   0
.Lc8575:
        .quad   0x3fb9999999999998      /* 0.85 - 0.75 (evaluated in double) */
        .quad   0
.Lc7525:
        .quad   0x3fe0000000000000      /* 0.75 - 0.25 = 0.5              */
        .quad   0

        .section .note.GNU-stack,"",@progbits
