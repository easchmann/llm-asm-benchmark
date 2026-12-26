    .section .rodata
    .align 16
.LC_absmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
.LC_one:
    .quad 0x3ff0000000000000   /* 1.0 */
.LC_dblmax:
    .quad 0x7fefffffffffffff   /* DBL_MAX */

    .text
    .globl spark_cfldt
    .type spark_cfldt,@function
spark_cfldt:
    /* rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl */

    movsd   .LC_one(%rip), %xmm5
    divsd   %xmm0, %xmm5          /* xmm5 = 1.0 / dx */

    xorpd   %xmm2, %xmm2          /* xmm2 = maxrate = 0 */

    mov     %rdi, %rcx            /* loop counter */
    mov     %rsi, %rdx            /* pointer into q */

.Lloop:
    movsd   (%rdx), %xmm6         /* rho */
    movsd   8(%rdx), %xmm7        /* u */
    movsd   32(%rdx), %xmm8       /* p */
    movsd   40(%rdx), %xmm9       /* gamma */

    mulsd   %xmm8, %xmm9          /* xmm9 = gamma * p */
    divsd   %xmm6, %xmm9          /* xmm9 = gamma * p / rho */
    sqrtsd  %xmm9, %xmm9          /* xmm9 = sqrt(gamma*p/rho) */

    andpd   .LC_absmask(%rip), %xmm7   /* xmm7 = |u| */
    addsd   %xmm9, %xmm7          /* xmm7 = |u| + sqrt(...) */
    mulsd   %xmm5, %xmm7          /* xmm7 = rate */

    maxsd   %xmm7, %xmm2          /* maxrate = max(maxrate, rate) */

    add     $56, %rdx
    dec     %rcx
    jnz     .Lloop

    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm2
    je      .Lzero

    divsd   %xmm2, %xmm1          /* xmm1 = cfl / maxrate */
    movapd  %xmm1, %xmm0
    ret

.Lzero:
    movsd   .LC_dblmax(%rip), %xmm0
    ret

    .size spark_cfldt, .-spark_cfldt
