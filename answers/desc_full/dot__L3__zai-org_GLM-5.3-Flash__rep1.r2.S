/* double dot(long n, const double *x, const double *y)          */
/* System V AMD64: n = rdi, x = rsi, y = rdx, result in xmm0     */
/* Plain SSE2 scalar loop: accumulates in the same order as the   */
/* naive C loop, one element at a time, so every rounding matches. */

    .text
    .globl  dot
    .type   dot, @function
dot:
    /* accumulator = 0.0 */
    xorpd   %xmm0, %xmm0

    /* index i = 0 */
    xorl    %eax, %eax

.Lloop:
    /* compare i against n; continue while i < n */
    cmpq    %rdi, %rax
    jae     .Lloop_end

    /* load x[i], multiply by y[i], add to accumulator */
    movsd   (%rsi,%rax,8), %xmm1
    mulsd   (%rdx,%rax,8), %xmm1
    addsd   %xmm1, %xmm0

    incq    %rax
    jmp     .Lloop

.Lloop_end:
    ret

.Lend_dot:
    .size   dot, .Lend_dot-dot
