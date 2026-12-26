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
    /* xmm4 <- lambda = 1/dx  (0/dx) */
    pxor    %xmm4, %xmm4
    divsd   %xmm0, %xmm4              /* xmm4 = 1/dx */

    /* xmm2 <- Rstar = 0 (running maximum, floored at zero) */
    pxor    %xmm2, %xmm2

.Lloop:
    test    %rdi, %rdi
    je      .Ldone

    /* scalars: rho = q[0], u = q[1], p = q[4], gamma = q[5] */
    movsd   (%rsi), %xmm0             /* rho */
    movsd   8(%rsi), %xmm5            /* u */
    movsd   32(%rsi), %xmm6           /* p */
    movsd   40(%rsi), %xmm7           /* gamma */

    mulsd   %xmm6, %xmm7              /* gamma * p */
    divsd   %xmm0, %xmm7              /* a^2 = gamma * p / rho */
    sqrtsd  %xmm7, %xmm0              /* sqrt(a^2) */

    andpd   .Labsmask(%rip), %xmm5    /* |u| */
    addsd   %xmm0, %xmm5              /* s = |u| + sqrt(a^2) */
    mulsd   %xmm4, %xmm5              /* R_i = s * lambda */

    maxsd   %xmm5, %xmm2              /* Rstar <- max(Rstar, R_i) */
    maxsd   .Lzero(%rip), %xmm2       /* enforce Rstar >= 0 */

    add     $56, %rsi                 /* 7 doubles per cell */
    dec     %rdi
    jne     .Lloop

.Ldone:
    /* Rstar == 0 -> DBL_MAX, otherwise cfl / Rstar */
    pxor    %xmm0, %xmm0
    ucomisd %xmm2, %xmm0
    jz      .Lzeropath                /* Rstar == 0 */
.Ldiv:
    movapd  %xmm1, %xmm0
    divsd   %xmm2, %xmm0              /* cfl / Rstar */
    ret
.Lzeropath:
    movsd   .Ldblmax(%rip), %xmm0
    ret

    .size   spark_cfldt, . - spark_cfldt

    .section .rodata
    .balign 16
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF          /* absolute value mask (low half) */
    .quad 0x7FFFFFFFFFFFFFFF          /* absolute value mask (high half) */

    .balign 16
.Lzero:
    .quad 0x0000000000000000          /* +0.0 */
    .quad 0x0000000000000000

    .balign 16
.Ldblmax:
    .quad 0x7FEFFFFFFFFFFFFF          /* DBL_MAX */
    .quad 0
