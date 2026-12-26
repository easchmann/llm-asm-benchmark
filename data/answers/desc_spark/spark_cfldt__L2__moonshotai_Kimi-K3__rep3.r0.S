/* spark_cfldt: CFL-limited timestep
 *
 *   double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 * System V ABI:
 *   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
 * Returns result in xmm0.
 */
    .text
    .p2align 4
    .globl  spark_cfldt
    .type   spark_cfldt, @function
spark_cfldt:
    /* lambda = 1.0 / dx in xmm6 */
    movabsq $0x3FF0000000000000, %rax   /* bit pattern of 1.0 */
    movq    %rax, %xmm6
    divsd   %xmm0, %xmm6                /* xmm6 = 1/dx */

    /* R* = 0.0 in xmm7 */
    xorpd   %xmm7, %xmm7

    /* xmm2 = 0x7fffffffffffffff in both lanes (fabs mask) */
    movabsq $0x7FFFFFFFFFFFFFFF, %rax
    movq    %rax, %xmm2
    punpcklqdq %xmm2, %xmm2

    testq   %rdi, %rdi
    jle     .Ldone

    .p2align 4
.Lloop:
    /* cell layout per 56 bytes:
       +0 rho, +8 u, +16 v, +24 w, +32 p, +40 gamma, +48 e */
    movsd   32(%rsi), %xmm5             /* p */
    mulsd   40(%rsi), %xmm5             /* gamma * p */
    divsd   (%rsi), %xmm5               /* a^2 = gamma*p/rho */
    sqrtsd  %xmm5, %xmm5                /* sqrt(a^2) */

    movsd   8(%rsi), %xmm4              /* u */
    andpd   %xmm2, %xmm4                /* |u| */

    addsd   %xmm4, %xmm5                /* s = |u| + sqrt(a^2) */
    mulsd   %xmm6, %xmm5                /* R_i = s * lambda */

    maxsd   %xmm5, %xmm7                /* R* = max(R*, R_i) */

    addq    $56, %rsi
    decq    %rdi
    jnz     .Lloop

.Ldone:
    /* if R* == 0 return DBL_MAX, else cfl / R* */
    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm7                /* compare R* against 0.0 */
    je      .Lzero

    movapd  %xmm1, %xmm0                /* cfl */
    divsd   %xmm7, %xmm0                /* cfl / R* */
    ret

.Lzero:
    movabsq $0x7FEFFFFFFFFFFFFF, %rax   /* DBL_MAX */
    movq    %rax, %xmm0
    ret

    .size   spark_cfldt, .-spark_cfldt

    .section .note.GNU-stack,"",@progbits
