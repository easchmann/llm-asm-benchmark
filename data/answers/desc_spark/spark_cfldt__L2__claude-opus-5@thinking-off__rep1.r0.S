    .text
    .globl spark_cfldt
    .type spark_cfldt, @function

/* double spark_cfldt(long n, const double *q, double dx, double cfl)
 *   rdi = n
 *   rsi = q
 *   xmm0 = dx
 *   xmm1 = cfl
 */
spark_cfldt:
    /* lambda = 1/dx */
    movsd   .Lone(%rip), %xmm2
    divsd   %xmm0, %xmm2          /* xmm2 = lambda */

    xorpd   %xmm3, %xmm3          /* xmm3 = R* = 0 */
    movsd   .Labsmask(%rip), %xmm7 /* abs mask */

    testq   %rdi, %rdi
    jle     .Ldone

.Lloop:
    movsd   0(%rsi), %xmm4        /* rho */
    movsd   32(%rsi), %xmm5       /* p   */
    movsd   40(%rsi), %xmm6       /* gamma */
    mulsd   %xmm6, %xmm5          /* gamma*p */
    divsd   %xmm4, %xmm5          /* a^2 */
    sqrtsd  %xmm5, %xmm5          /* a */
    movsd   8(%rsi), %xmm4        /* u */
    andpd   %xmm7, %xmm4          /* |u| */
    addsd   %xmm4, %xmm5          /* s */
    mulsd   %xmm2, %xmm5          /* R_i = s*lambda */
    maxsd   %xmm3, %xmm5
    movapd  %xmm5, %xmm3

    addq    $56, %rsi
    decq    %rdi
    jnz     .Lloop

.Ldone:
    /* if R* == 0 -> DBL_MAX else cfl / R* */
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm3
    jne     .Ldiv
    jp      .Ldiv
    movsd   .Ldblmax(%rip), %xmm0
    ret

.Ldiv:
    movapd  %xmm1, %xmm0
    divsd   %xmm3, %xmm0
    ret

    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 16
.Lone:
    .quad 0x3FF0000000000000
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
.Ldblmax:
    .quad 0x7FEFFFFFFFFFFFFF
