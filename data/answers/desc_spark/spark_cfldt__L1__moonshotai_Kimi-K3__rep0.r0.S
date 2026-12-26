/*
 * double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 * System V AMD64:
 *   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
 *   returns dt in xmm0
 *
 * Per cell (7 doubles: rho, u, v, w, p, gamma, e):
 *   rate = (|u| + sqrt(gamma*p/rho)) * (1/dx)
 * maxrate = max over cells; returns cfl/maxrate, or DBL_MAX if maxrate == 0.
 *
 * Since 1/dx > 0 and rounding is monotone, max_i(round(s_i*(1/dx))) equals
 * round(max_i(s_i)*(1/dx)), so the (1/dx) factor is applied once at the end.
 */
    .text
    .p2align 4
    .globl  spark_cfldt
    .type   spark_cfldt, @function
spark_cfldt:
    movsd   .LC_one(%rip), %xmm2        /* 1.0              */
    divsd   %xmm0, %xmm2                /* xmm2 = 1/dx      */
    xorpd   %xmm3, %xmm3                /* max accumulator  */
    movsd   .LC_abs(%rip), %xmm7        /* sign-bit mask    */
    testq   %rdi, %rdi
    jle     .Lfinish

    .p2align 4
.Lcell:
    movsd    8(%rsi), %xmm0             /* u                */
    andpd   %xmm7, %xmm0                /* |u|              */
    movsd   40(%rsi), %xmm5             /* gamma            */
    mulsd   32(%rsi), %xmm5             /* gamma * p        */
    divsd    0(%rsi), %xmm5             /* gamma * p / rho  */
    sqrtsd  %xmm5, %xmm5                /* sound speed      */
    addsd   %xmm5, %xmm0                /* |u| + cs         */
    maxsd   %xmm0, %xmm3                /* running max      */
    addq    $56, %rsi                   /* next cell        */
    decq    %rdi
    jne     .Lcell

.Lfinish:
    mulsd   %xmm2, %xmm3                /* maxrate = max*(1/dx) */
    xorpd   %xmm4, %xmm4
    ucomisd %xmm4, %xmm3                /* maxrate == 0 ?   */
    je      .Lzero
    movsd   %xmm1, %xmm0
    divsd   %xmm3, %xmm0                /* cfl / maxrate    */
    ret

.Lzero:
    movsd   .LC_dblmax(%rip), %xmm0     /* DBL_MAX          */
    ret
    .size   spark_cfldt, .-spark_cfldt

    .section .rodata
    .p2align 3
.LC_one:    .double 1.0
.LC_abs:    .quad   0x7fffffffffffffff      /* clear sign bit */
.LC_dblmax: .quad   0x7fefffffffffffff      /* DBL_MAX        */

    .section .note.GNU-stack,"",@progbits
