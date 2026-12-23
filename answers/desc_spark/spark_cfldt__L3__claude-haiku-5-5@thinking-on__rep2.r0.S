/* spark_cfldt: largest stable timestep for n cells.
 *
 * double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 * Cell i starts at q + 7*i (7 doubles per cell):
 *   +0 density, +8 u, +16 v, +24 w, +32 pressure, +40 gamma, +48 energy
 *
 * rate_i = (|u_i| + sqrt(gamma_i * p_i / rho_i)) * (1/dx)
 * result = cfl / max_i(rate_i), or DBL_MAX if the maximum rate is zero.
 *
 * Uses only SSE2 scalar instructions; does not call any other function.
 */

    .text
    .globl spark_cfldt
    .type  spark_cfldt, @function

spark_cfldt:
    /* Arguments: rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl */

    testq   %rdi, %rdi
    jle     .Lzero_rate                 /* n < 1: treat maximum rate as zero */

    /* xmm3 = 1.0 / dx */
    movabsq $0x3FF0000000000000, %rax   /* 1.0 */
    movq    %rax, %xmm3
    divsd   %xmm0, %xmm3                /* xmm3 = 1.0 / dx */

    /* xmm4 = running maximum rate, initialised to 0.0 */
    pxor    %xmm4, %xmm4

    /* xmm7 = 0x7FFFFFFFFFFFFFFF in each 64-bit lane (abs mask) */
    pcmpeqd %xmm7, %xmm7
    psrlq   $1, %xmm7

    movq    %rdi, %rcx                  /* loop counter */
    movq    %rsi, %rdx                  /* cell pointer */

.Lloop:
    movsd   8(%rdx), %xmm5              /* u */
    andpd   %xmm7, %xmm5                /* |u| */

    movsd   32(%rdx), %xmm6             /* p */
    movsd   40(%rdx), %xmm8             /* gamma */
    mulsd   %xmm8, %xmm6                /* gamma * p */
    movsd   0(%rdx), %xmm8              /* rho */
    divsd   %xmm8, %xmm6                /* gamma * p / rho */
    sqrtsd  %xmm6, %xmm6                /* sound speed c */

    addsd   %xmm5, %xmm6                /* |u| + c */
    mulsd   %xmm3, %xmm6                /* rate = (|u| + c) / dx */
    maxsd   %xmm6, %xmm4                /* running maximum */

    addq    $56, %rdx                   /* next cell: 7 doubles */
    decq    %rcx
    jnz     .Lloop

    /* If maximum rate is zero, return DBL_MAX */
    pxor    %xmm5, %xmm5
    ucomisd %xmm5, %xmm4
    je      .Lzero_rate

    /* return cfl / maxrate */
    movapd  %xmm1, %xmm0
    divsd   %xmm4, %xmm0
    ret

.Lzero_rate:
    movabsq $0x7FEFFFFFFFFFFFFF, %rax   /* DBL_MAX */
    movq    %rax, %xmm0
    ret

    .size spark_cfldt, .-spark_cfldt

    .section .note.GNU-stack,"",@progbits
