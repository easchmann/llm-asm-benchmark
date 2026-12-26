    .text
    .globl spark_cfldt
    .type spark_cfldt, @function

/* double spark_cfldt(long n, const double *q, double dx, double cfl)
     rdi   = n
     rsi   = q
     xmm0  = dx
     xmm1  = cfl
*/

spark_cfldt:
    /* xmm2 = max rate accumulator = 0 */
    xorpd   %xmm2, %xmm2
    /* xmm3 = 1/dx */
    movsd   .Lone(%rip), %xmm3
    divsd   %xmm0, %xmm3

    /* xmm7 = absolute-value mask */
    movsd   .Labsmask(%rip), %xmm7

.Lloop:
    /* q[0]=density, q[1]=vx, q[4]=pressure, q[5]=gamma */
    movsd   8(%rsi), %xmm4          /* vx */
    andpd   %xmm7, %xmm4            /* |vx| */

    movsd   40(%rsi), %xmm5         /* gamma */
    mulsd   32(%rsi), %xmm5         /* gamma * p */
    divsd   0(%rsi), %xmm5          /* gamma * p / rho */
    sqrtsd  %xmm5, %xmm5            /* sound speed */

    addsd   %xmm5, %xmm4            /* |vx| + cs */
    mulsd   %xmm3, %xmm4            /* times 1/dx */

    maxsd   %xmm4, %xmm2

    addq    $56, %rsi
    decq    %rdi
    jnz     .Lloop

    /* when the maximum rate is zero, return DBL_MAX */
    xorpd   %xmm0, %xmm0
    ucomisd %xmm2, %xmm0
    jne     .Ldiv
    jp      .Ldiv
    movsd   .Ldblmax(%rip), %xmm0
    ret

.Ldiv:
    movapd  %xmm1, %xmm0
    divsd   %xmm2, %xmm0
    ret

    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 8
.Lone:
    .quad 0x3ff0000000000000        /* 1.0 */
.Labsmask:
    .quad 0x7fffffffffffffff
.Ldblmax:
    .quad 0x7fefffffffffffff        /* DBL_MAX */
