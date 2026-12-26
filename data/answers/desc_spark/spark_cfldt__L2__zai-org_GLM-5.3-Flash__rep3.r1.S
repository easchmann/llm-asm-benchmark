    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function

/*
 * double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 * System V ABI:
 *   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
 * Returns the CFL timestep in xmm0.
 */

spark_cfldt:
    /* xmm4 <- lambda = 1/dx */
    pxor    xmm4, xmm4
    divsd   xmm4, xmm0

    /* xmm2 <- R* = 0 (running maximum, floored at zero) */
    pxor    xmm2, xmm2

.Lloop:
    test    rdi, rdi
    je      .Ldone

    /* scalars: rho = q[0], u = q[1], p = q[4], gamma = q[5] */
    movsd   xmm0, (%rsi)            /* rho */
    movsd   xmm5, 8(%rsi)           /* u */
    movsd   xmm6, 32(%rsi)          /* p */
    movsd   xmm7, 40(%rsi)          /* gamma */

    mulsd   xmm7, xmm6              /* gamma * p */
    divsd   xmm7, xmm0              /* a^2 = gamma * p / rho */
    sqrtsd  xmm0, xmm7              /* sqrt(a^2) */

    andpd   xmm5, .Labsmask(%rip)   /* |u| */
    addsd   xmm5, xmm0              /* s = |u| + sqrt(a^2) */
    mulsd   xmm5, xmm4              /* R_i = s * lambda */

    maxsd   xmm2, xmm5              /* R* <- max(R*, R_i) */
    maxsd   xmm2, .Lzero(%rip)      /* enforce R* >= 0 */

    add     rsi, 56                 /* 7 doubles per cell */
    dec     rdi
    jne     .Lloop

.Ldone:
    /* R* == 0 -> DBL_MAX, otherwise cfl / R* */
    pxor    xmm0, xmm0
    ucomisd xmm2, xmm0
    jnz     .Ldiv                   /* R* != 0 */
    movsd   xmm0, .Ldblmax(%rip)
    ret

.Ldiv:
    movapd  xmm0, xmm1
    divsd   xmm0, xmm2              /* cfl / R* */
    ret

    .size   spark_cfldt, . - spark_cfldt

    .section .rodata
    .balign 16
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF        /* absolute value mask (low) */
    .quad 0x7FFFFFFFFFFFFFFF        /* absolute value mask (high) */

    .balign 16
.Lzero:
    .quad 0x0000000000000000        /* +0.0 */
    .quad 0x0000000000000000

    .balign 16
.Ldblmax:
    .quad 0x7FEFFFFFFFFFFFFF        /* DBL_MAX */
    .quad 0
