    .text
    .globl spark_cfldt
    .type   spark_cfldt, @function

/* double spark_cfldt(long n, const double *q, double dx, double cfl)
 *   rdi = n
 *   rsi = q
 *   xmm0 = dx
 *   xmm1 = cfl
 */
spark_cfldt:
    .cfi_startproc
    /* invdx = 1.0 / dx */
    movsd   .LC_one(%rip), %xmm3
    divsd   %xmm0, %xmm3            /* xmm3 = 1/dx */

    xorpd   %xmm2, %xmm2            /* xmm2 = max rate = 0 */

    /* loop over cells */
.Lloop:
    movsd   8(%rsi), %xmm4          /* vx */
    andpd   .LC_absmask(%rip), %xmm4 /* |vx| */

    movsd   32(%rsi), %xmm5         /* pressure */
    mulsd   40(%rsi), %xmm5         /* gamma * p */
    divsd   0(%rsi), %xmm5          /* / density */
    sqrtsd  %xmm5, %xmm5            /* sound speed */

    addsd   %xmm5, %xmm4            /* |vx| + cs */
    mulsd   %xmm3, %xmm4            /* * (1/dx) */

    maxsd   %xmm4, %xmm2            /* max */

    addq    $56, %rsi               /* 7 doubles per cell */
    decq    %rdi
    jne     .Lloop

    /* if maxrate == 0 -> return DBL_MAX */
    xorpd   %xmm0, %xmm0
    ucomisd %xmm2, %xmm0
    jne     .Lnonzero
    jp      .Lnonzero
    movsd   .LC_dblmax(%rip), %xmm0
    ret

.Lnonzero:
    movapd  %xmm1, %xmm0
    divsd   %xmm2, %xmm0
    ret
    .cfi_endproc
    .size   spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 16
.LC_absmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
    .align 8
.LC_one:
    .double 1.0
.LC_dblmax:
    .quad   0x7fefffffffffffff

    .section .note.GNU-stack,"",@progbits
