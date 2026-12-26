    .section .rodata
    .p2align 4
.L_abs_mask:
    .quad   0x7fffffffffffffff
    .quad   0
.L_one:
    .quad   0x3ff0000000000000       /* 1.0 */
.L_dbl_max:
    .quad   0x7fefffffffffffff       /* DBL_MAX */

    .text
    .p2align 4
    .globl  spark_cfldt
    .type   spark_cfldt, @function
spark_cfldt:
    /*
     * rdi = n, rsi = q
     * xmm0 = dx, xmm1 = cfl
     */
    movsd   .L_one(%rip), %xmm5
    divsd   %xmm0, %xmm5             /* xmm5 = 1 / dx */
    movapd  .L_abs_mask(%rip), %xmm6
    xorpd   %xmm4, %xmm4             /* maxrate = 0 */

.L_cell_loop:
    movsd   8(%rsi), %xmm2           /* x-velocity */
    andpd   %xmm6, %xmm2             /* |u| */

    movsd   40(%rsi), %xmm3          /* gamma */
    mulsd   32(%rsi), %xmm3          /* gamma * pressure */
    divsd   (%rsi), %xmm3            /* gamma * pressure / density */
    sqrtsd  %xmm3, %xmm3             /* sound speed */

    addsd   %xmm2, %xmm3             /* |u| + sound speed */
    mulsd   %xmm5, %xmm3             /* rate */

    ucomisd %xmm4, %xmm3
    jbe     .L_keep_max              /* also skips an unordered rate */
    movsd   %xmm3, %xmm4

.L_keep_max:
    addq    $56, %rsi                /* seven doubles per cell */
    decq    %rdi
    jne     .L_cell_loop

    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm4
    je      .L_zero_maxrate

    movapd  %xmm1, %xmm0
    divsd   %xmm4, %xmm0             /* cfl / maxrate */
    ret

.L_zero_maxrate:
    movsd   .L_dbl_max(%rip), %xmm0
    ret

    .size   spark_cfldt, .-spark_cfldt
    .section .note.GNU-stack,"",@progbits
