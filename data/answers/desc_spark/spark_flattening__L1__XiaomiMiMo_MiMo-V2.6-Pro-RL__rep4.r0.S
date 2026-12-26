/*  void spark_flattening(long n, const double *q, double *flat);
 *
 *  Memory layout of q (7 doubles per cell c, cells -3 .. n+2):
 *      q[7*(c+3)+0]  density           (unused here)
 *      q[7*(c+3)+1]  x-velocity  u[c]
 *      q[7*(c+3)+4]  pressure    p[c]
 *      q[7*(c+3)+5]  gamma[c]
 *
 *  A cell occupies 56 bytes.  With P0 = q + 200 (address of p[0]),
 *      p[c]     at P0 + 56c
 *      u[c]     at P0 + 56c - 24
 *      gamma[c] at P0 + 56c + 8
 *
 *  Algorithm note: the reference code's inner loop builds a value f(j)
 *  that depends only on the cell j, and then takes the minimum of
 *  f(i-1), f(i), f(i+1) (the initial m = 1 is irrelevant because f <= 1
 *  always).  We therefore compute f for j = -1 .. n and keep a sliding
 *  window of three consecutive values: flat[i] = min(f[i-1], f[i], f[i+1]).
 *
 *  All masking/clamping is done branchlessly with bitwise AND/ANDNOT/OR,
 *  so the result is bit-identical to the reference description
 *  (divisions are performed in the very same order; the division by
 *  (0.75-0.25) == 0.5 is replaced by a doubling, which is bitwise exact).
 *
 *  Scratch: %rax, %rcx, %rdx, %rdi, %rsi, %xmm0..%xmm5 (all caller saved).
 */

        .text
        .globl  spark_flattening
        .type   spark_flattening, @function

/* ------------------------------------------------------------------ *
 * fcalc: evaluate f for the cell j whose p[j] is at (%rax).
 *        Result in %xmm0, scratch: %xmm1, %xmm2, %xmm3.
 * ------------------------------------------------------------------ */
        .macro  fcalc
        /* d1 = |p[j+1] - p[j-1]|                                     */
        movsd   56(%rax), %xmm1                /* p[j+1]              */
        subsd   -56(%rax), %xmm1               /* p[j+1] - p[j-1]     */
        andpd   .Labs(%rip), %xmm1             /* d1                  */

        /* d2 = |p[j+2] - p[j-2]|                                     */
        movsd   112(%rax), %xmm2               /* p[j+2]              */
        subsd   -112(%rax), %xmm2              /* p[j+2] - p[j-2]     */
        andpd   .Labs(%rip), %xmm2             /* d2                  */
        maxsd   .L1e99(%rip), %xmm2            /* max(d2, 1e-99)      */

        /* beta = d1 / max(d2, 1e-99)                                 */
        movsd   %xmm1, %xmm3
        divsd   %xmm2, %xmm3                   /* beta                */

        /* z = d1 / (gamma[j] * p[j])                                 */
        movsd   (%rax), %xmm2                  /* p[j]                */
        mulsd   8(%rax), %xmm2                 /* p[j] * gamma[j]     */
        divsd   %xmm2, %xmm1                   /* z                   */

        /* f0 = max(0, min(1, (0.85 - beta) / (0.85 - 0.75)))         */
        movsd   .L085(%rip), %xmm2
        subsd   %xmm3, %xmm2                   /* 0.85 - beta         */
        divsd   .Ld0(%rip), %xmm2              /* /(0.85 - 0.75)      */
        movsd   .Lone(%rip), %xmm3
        minsd   %xmm2, %xmm3                   /* min(1, x)           */
        xorpd   %xmm2, %xmm2                   /* +0.0                */
        maxsd   %xmm2, %xmm3                   /* max(0, min(1, x))   */

        /* mask = (u[j+1] < u[j-1])                                   */
        movsd   32(%rax), %xmm2                /* u[j+1]              */
        cmpltsd -80(%rax), %xmm2               /* u[j+1] < u[j-1]     */

        /* f = f0 or max(f0, min(1, (0.75 - z) / (0.75 - 0.25)))      */
        movsd   .L075(%rip), %xmm0
        subsd   %xmm1, %xmm0                   /* 0.75 - z            */
        addsd   %xmm0, %xmm0                   /* /(0.75 - 0.25)      */
        movsd   .Lone(%rip), %xmm1
        minsd   %xmm0, %xmm1                   /* min(1, g)           */
        maxsd   %xmm1, %xmm3                   /* max(f0, min(1, g))  */

        /* if (!mask) f = 1.0                                         */
        andpd   %xmm2, %xmm3                   /* f where mask        */
        movsd   .Lone(%rip), %xmm0
        andnpd  %xmm0, %xmm2                   /* 1.0 where !mask     */
        orpd    %xmm2, %xmm3                   /* combined            */
        movapd  %xmm3, %xmm0
        .endm

/* ------------------------------------------------------------------ */
        .p2align 4
spark_flattening:
        /* rdi = n, rsi = q, rdx = flat */
        testq   %rdi, %rdi
        jz      .Ldone

        leaq    200(%rsi), %rax                /* rax = &p[0]         */
        subq    $56, %rax                      /* rax = &p[-1]        */
        fcalc
        movapd  %xmm0, %xmm4                   /* f[-1]               */
        addq    $56, %rax                      /* rax = &p[0]         */
        fcalc
        movapd  %xmm0, %xmm5                   /* f[0]                */

        movq    %rdi, %rcx                     /* n iterations        */
.Lloop:
        addq    $56, %rax                      /* rax = &p[j]         */
        fcalc                                  /* %xmm0 = f[j]        */
        minsd   %xmm0, %xmm4                   /* min(f[j-2], f[j])   */
        minsd   %xmm5, %xmm4                   /* min(f[j-2],f[j-1],f[j]) */
        movsd   %xmm4, (%rdx)                  /* flat[j-1]           */
        movapd  %xmm5, %xmm4                   /* slide window        */
        movapd  %xmm0, %xmm5
        addq    $8, %rdx
        decq    %rcx
        jnz     .Lloop

.Ldone:
        ret
        .size   spark_flattening, .-spark_flattening

/* ------------------------------------------------------------------ */
        .section .rodata

        .p2align 4
.Labs:
        .quad   0x7fffffffffffffff             /* |x| bit mask        */

        .p2align 3
.Ld0:
        .quad   0x3fb9999999999998             /* double (0.85-0.75)  */
.Lone:
        .quad   0x3ff0000000000000             /* 1.0                 */
.L085:
        .quad   0x3feb333333333333             /* 0.85                */
.L075:
        .quad   0x3fe8000000000000             /* 0.75                */
.L1e99:
        .double 1.0e-99                        /* 1e-99               */

        .section .note.GNU-stack,"",@progbits
