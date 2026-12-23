    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function

/*
 * double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 * System V AMD64, GNU/AT&T syntax.
 *   rdi   = n
 *   rsi   = q  (7 doubles per cell: rho, u, v, w, p, gamma, e)
 *   xmm0  = dx
 *   xmm1  = cfl
 *   return in xmm0
 *
 * Computes:
 *   lambda = 1/dx
 *   R_i    = (|u_i| + sqrt(gamma_i * p_i / rho_i)) * lambda
 *   R*     = max(0, max_i R_i)
 *   result = cfl / R*   if R* != 0
 *          = DBL_MAX    if R* == 0
 */

spark_cfldt:
    /* xmm3 <- lambda = 1.0/dx */
    movsd   .Lc_one(%rip), %xmm3
    divsd   %xmm0, %xmm3

    /* xmm4 <- |x| sign mask (in low lane) */
    movsd   .Lc_abs(%rip), %xmm4

    /* xmm2 <- R* = 0 */
    pxor    %xmm2, %xmm2

.Lloop:
    /* load scalars of this cell */
    movsd   (%rsi), %xmm0             /* rho  = q[7*i+0] */
    movsd   8(%rsi), %xmm5            /* u    = q[7*i+1] */
    movsd   32(%rsi), %xmm6           /* p    = q[7*i+4] */
    movsd   40(%rsi), %xmm7           /* gamma= q[7*i+5] */

    /* a^2 = gamma * p / rho ; a = sqrt(a^2) */
    mulsd   %xmm6, %xmm7
    divsd   %xmm0, %xmm7
    sqrtsd  %xmm7, %xmm0              /* xmm0 = a */

    /* s = |u| + a */
    andpd   %xmm4, %xmm5              /* |u| */
    addsd   %xmm0, %xmm5              /* s */

    /* R_i = s * lambda ; R* = max(R*, R_i) */
    mulsd   %xmm3, %xmm5
    maxsd   %xmm5, %xmm2

    /* next cell */
    addq    $56, %rsi
    decq    %rdi
    jne     .Lloop

    /*
     * R* >= +0.0 always, so R* == 0.0 exactly when its bit pattern is 0.
     * Test that with integer ops: if zero -> DBL_MAX, else cfl / R*.
     */
    movq    %xmm2, %rax
    testq   %rax, %rax
    jne     .Lhave
    movsd   .Lc_dblmax(%rip), %xmm0   /* R* == 0 -> DBL_MAX */
    ret
.Lhave:
    movapd  %xmm1, %xmm0
    divsd   %xmm2, %xmm0              /* cfl / R* */
    ret

    .size   spark_cfldt, . - spark_cfldt

    .section .rodata
    .p2align 3
.Lc_one:
    .quad   0x3FF0000000000000        /* 1.0 */
    .p2align 3
.Lc_abs:
    .quad   0x7FFFFFFFFFFFFFFF        /* abs mask */
    .quad   0x7FFFFFFFFFFFFFFF
    .p2align 3
.Lc_dblmax:
    .quad   0x7FEFFFFFFFFFFFFF        /* DBL_MAX */
