/*
 * double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 * System V AMD64 ABI:
 *   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl. Returns in xmm0.
 *
 * Per cell i:  a2 = gamma*p/rho,  s = |u| + sqrt(a2),  R = s*lambda,
 *              m = cfl*R, and (R*, M*) is updated when m > M* = cfl*R*.
 * Result: cfl/R* if R* != 0, else DBL_MAX.
 *
 * Scalar SSE2 implementation. Uses no calls, no AVX-512.
 */

    .text
    .globl spark_cfldt
    .type  spark_cfldt, @function

spark_cfldt:
    /* lambda = 1.0 / dx */
    movabsq $0x3FF0000000000000, %rax     /* 1.0 */
    movq    %rax, %xmm2
    divsd   %xmm0, %xmm2                  /* xmm2 = lambda */

    xorpd   %xmm3, %xmm3                  /* xmm3 = R*  = 0 */
    xorpd   %xmm4, %xmm4                  /* xmm4 = cfl*R* = 0 */

    /* xmm15 = 0x7FFF...F (absolute-value mask) */
    pcmpeqd %xmm15, %xmm15
    psrlq   $1, %xmm15

    testq   %rdi, %rdi
    jle     .Ldone
    movq    %rdi, %rcx                    /* loop counter */

.Lloop:
    movsd   0(%rsi), %xmm5                /* rho   */
    movsd   8(%rsi), %xmm6                /* u     */
    movsd   32(%rsi), %xmm7               /* p     */
    movsd   40(%rsi), %xmm8               /* gamma */

    mulsd   %xmm7, %xmm8                  /* gamma*p */
    divsd   %xmm5, %xmm8                  /* a^2 = gamma*p/rho */
    sqrtsd  %xmm8, %xmm8                  /* a */

    movapd  %xmm6, %xmm9
    andpd   %xmm15, %xmm9                 /* |u| */
    addsd   %xmm8, %xmm9                  /* s = |u| + a */
    mulsd   %xmm2, %xmm9                  /* R = s*lambda */

    movapd  %xmm9, %xmm10
    mulsd   %xmm1, %xmm10                 /* m = cfl*R */

    comisd  %xmm4, %xmm10                 /* m vs M* */
    jbe     .Lskip                        /* not greater (or unordered): skip */
    movapd  %xmm9, %xmm3                  /* R* = R */
    movapd  %xmm10, %xmm4                 /* M* = m */

.Lskip:
    addq    $56, %rsi                     /* next cell: 7 doubles */
    decq    %rcx
    jnz     .Lloop

.Ldone:
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm3                  /* R* == 0 ? */
    je      .Lmax

    movapd  %xmm1, %xmm0
    divsd   %xmm3, %xmm0                  /* cfl / R* */
    ret

.Lmax:
    movabsq $0x7FEFFFFFFFFFFFFF, %rax     /* DBL_MAX */
    movq    %rax, %xmm0
    ret

    .size spark_cfldt, .-spark_cfldt

    .section .note.GNU-stack,"",@progbits
