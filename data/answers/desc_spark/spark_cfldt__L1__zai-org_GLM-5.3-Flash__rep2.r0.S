/* spark_cfldt - compute stable time-step factor from primitive state array.
 *
 * double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 * System V AMD64 args: rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
 * Result in xmm0.
 */

    .section .rodata
    .align 16
.Labsmask:                      /* mask to clear sign bit (abs) */
    .quad 0x7fffffffffffffff
    .quad 0
.Lone:                          /* 1.0 */
    .quad 0x3ff0000000000000
.Ldblmax:                       /* DBL_MAX */
    .quad 0x7fefffffffffffff

    .text
    .globl spark_cfldt
    .type  spark_cfldt, @function
spark_cfldt:
    /* xmm3 = maxrate = 0 */
    pxor    %xmm3, %xmm3

    /* xmm5 = 1.0 / dx  (formula uses the reciprocal explicitly) */
    movsd   .Lone(%rip), %xmm5
    divsd   %xmm0, %xmm5

.Lloop:
    /* xmm6 = |u| */
    movsd   8(%rsi), %xmm6
    andpd   .Labsmask(%rip), %xmm6

    /* xmm7 = sqrt(gamma * p / rho) */
    movsd   40(%rsi), %xmm7         /* gamma      */
    mulsd   32(%rsi), %xmm7         /* gamma * p  */
    divsd   (%rsi), %xmm7           /* / rho      */
    sqrtsd  %xmm7, %xmm7

    /* rate = (|u| + soundspeed) * (1/dx) */
    addsd   %xmm6, %xmm7
    mulsd   %xmm5, %xmm7

    /* maxrate = max(maxrate, rate) */
    maxsd   %xmm7, %xmm3

    add     $56, %rsi               /* next cell (7 doubles) */
    sub     $1, %rdi
    jne     .Lloop

    /* if maxrate != 0 -> cfl / maxrate, else DBL_MAX */
    pxor    %xmm2, %xmm2
    comisd  %xmm2, %xmm3
    jne     .Lhave
    movsd   .Ldblmax(%rip), %xmm0
    ret
.Lhave:
    movapd  %xmm1, %xmm0
    divsd   %xmm3, %xmm0
    ret
    .size spark_cfldt, .-spark_cfldt

    .section .note.GNU-stack,"",@progbits
