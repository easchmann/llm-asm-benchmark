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
    .cfi_startproc
    /* lambda = 1.0 / dx */
    movsd   .LC_one(%rip), %xmm2
    divsd   %xmm0, %xmm2          /* xmm2 = lambda */

    xorpd   %xmm3, %xmm3          /* xmm3 = R* = 0 */
    movsd   .LC_absmask(%rip), %xmm4  /* abs mask */

    testq   %rdi, %rdi
    jle     .Ldone

.Lloop:
    /* load fields */
    movsd   0(%rsi), %xmm5        /* rho */
    movsd   8(%rsi), %xmm6        /* u */
    movsd   32(%rsi), %xmm7       /* p */
    movsd   40(%rsi), %xmm0       /* gamma */

    mulsd   %xmm7, %xmm0          /* gamma*p */
    divsd   %xmm5, %xmm0          /* a^2 */
    sqrtsd  %xmm0, %xmm0          /* a */
    andpd   %xmm4, %xmm6          /* |u| */
    addsd   %xmm6, %xmm0          /* s = |u| + a */
    mulsd   %xmm2, %xmm0          /* R_i = s * lambda */

    /* if (cfl*R_i > cfl*R*) R* = R_i  -- cfl > 0, so equivalent to R_i > R* */
    movsd   %xmm1, %xmm6
    mulsd   %xmm0, %xmm6          /* cfl*R_i */
    movsd   %xmm1, %xmm7
    mulsd   %xmm3, %xmm7          /* cfl*R* */
    comisd  %xmm7, %xmm6
    jbe     .Lskip
    movapd  %xmm0, %xmm3
.Lskip:
    addq    $56, %rsi
    decq    %rdi
    jne     .Lloop

.Ldone:
    xorpd   %xmm0, %xmm0
    ucomisd %xmm3, %xmm0
    jne     .Lnonzero
    jp      .Lnonzero
    /* R* == 0 -> DBL_MAX */
    movsd   .LC_dblmax(%rip), %xmm0
    ret

.Lnonzero:
    movapd  %xmm1, %xmm0
    divsd   %xmm3, %xmm0
    ret
    .cfi_endproc
    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 16
.LC_one:
    .quad 0x3ff0000000000000
.LC_absmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.LC_dblmax:
    .quad 0x7fefffffffffffff

    .section .note.GNU-stack,"",@progbits
