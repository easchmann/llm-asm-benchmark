/* double dot(long n, const double *x, const double *y)
 * System V AMD64 ABI: n in %rdi, x in %rsi, y in %rdx, result in %xmm0.
 * Uses SSE2 only: two packed accumulators (4 products per iteration),
 * then a scalar loop for the remaining 0-3 elements. */

    .text
    .globl dot
    .type dot, @function
dot:
    xorpd   %xmm0, %xmm0            /* acc0 = {0, 0} */
    xorpd   %xmm1, %xmm1            /* acc1 = {0, 0} */
    xorl    %eax, %eax              /* i = 0 */
    movq    %rdi, %rcx
    andq    $-4, %rcx               /* rcx = n rounded down to a multiple of 4 */

.Lloop4:
    cmpq    %rcx, %rax
    jge     .Lcombine
    movupd  (%rsi,%rax,8), %xmm2    /* x[i..i+1] */
    movupd  (%rdx,%rax,8), %xmm3    /* y[i..i+1] */
    mulpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0
    movupd  16(%rsi,%rax,8), %xmm4  /* x[i+2..i+3] */
    movupd  16(%rdx,%rax,8), %xmm5  /* y[i+2..i+3] */
    mulpd   %xmm5, %xmm4
    addpd   %xmm4, %xmm1
    addq    $4, %rax
    jmp     .Lloop4

.Lcombine:
    addpd   %xmm1, %xmm0            /* merge the two accumulators */

.Lscalar:
    cmpq    %rdi, %rax
    jge     .Lhsum
    movsd   (%rsi,%rax,8), %xmm2
    mulsd   (%rdx,%rax,8), %xmm2
    addsd   %xmm2, %xmm0            /* adds only to lane 0 */
    addq    $1, %rax
    jmp     .Lscalar

.Lhsum:
    movapd  %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1           /* xmm1 low lane = lane 1 of xmm0 */
    addsd   %xmm1, %xmm0            /* result in low lane of xmm0 */
    ret
    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
