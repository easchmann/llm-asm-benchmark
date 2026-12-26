    .text
    .globl  dot
    .type   dot, @function
dot:
    /* rdi = n, rsi = x, rdx = y ; return value in xmm0 */
    xorps   %xmm0, %xmm0            /* s = 0.0 */
    xorl    %eax, %eax              /* i = 0 */
.Ldot_loop:
    movsd   (%rsi,%rax,8), %xmm1    /* xmm1 = x[i] */
    mulsd   (%rdx,%rax,8), %xmm1    /* xmm1 = x[i] * y[i] */
    addsd   %xmm1, %xmm0            /* s += x[i] * y[i] */
    addq    $1, %rax                /* i++ */
    cmpq    %rax, %rdi
    jne     .Ldot_loop              /* loop while i != n (n >= 1) */
    ret
    .size   dot, .-dot
    .section .note.GNU-stack,"",@progbits
