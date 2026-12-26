/* call-id: 617350 */
    .section .rodata
    .align 16
abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
one_const:
    .double 1.0
    .align 8
dbl_max_const:
    .quad 0x7fefffffffffffff

    .text
    .globl spark_cfldt
    .type spark_cfldt, @function
spark_cfldt:
    /* rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl */

    movsd   one_const(%rip), %xmm9
    divsd   %xmm0, %xmm9          /* xmm9 = 1.0 / dx */

    xorpd   %xmm2, %xmm2          /* xmm2 = maxrate = 0 */

    xor     %rcx, %rcx
    mov     %rsi, %rax            /* rax = pointer to current cell */

.Lloop:
    movsd   (%rax), %xmm3         /* rho */
    movsd   8(%rax), %xmm4        /* u   */
    movsd   32(%rax), %xmm5       /* p   */
    movsd   40(%rax), %xmm6       /* gamma */

    mulsd   %xmm5, %xmm6          /* gamma*p */
    divsd   %xmm3, %xmm6          /* gamma*p/rho */
    sqrtsd  %xmm6, %xmm6          /* sqrt(gamma*p/rho) */

    andpd   abs_mask(%rip), %xmm4 /* |u| */

    addsd   %xmm4, %xmm6          /* |u| + sqrt(...) */
    mulsd   %xmm9, %xmm6          /* rate */

    ucomisd %xmm2, %xmm6          /* compare rate vs maxrate */
    jbe     .Lskip
    movsd   %xmm6, %xmm2          /* maxrate = rate */
.Lskip:

    add     $56, %rax
    inc     %rcx
    cmp     %rdi, %rcx
    jl      .Lloop

    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm2
    je      .Lzero

    divsd   %xmm2, %xmm1          /* cfl / maxrate */
    movapd  %xmm1, %xmm0
    ret

.Lzero:
    movsd   dbl_max_const(%rip), %xmm0
    ret

    .size spark_cfldt, .-spark_cfldt
