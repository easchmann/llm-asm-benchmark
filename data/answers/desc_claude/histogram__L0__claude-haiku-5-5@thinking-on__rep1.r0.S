/* histogram.S
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * System V AMD64 arguments:
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 */

    .text
    .globl  histogram
    .type   histogram, @function

histogram:
    /* Phase 1: hist[0..nbins-1] = 0, two longs per store using SSE2 */
    movq    %rdx, %r8               /* r8 = nbins */
    pxor    %xmm0, %xmm0            /* xmm0 = {0, 0} */
    xorq    %rax, %rax              /* b = 0 */
    movq    %r8, %r9
    andq    $-2, %r9                /* r9 = nbins rounded down to even */

.Lzero_pairs:
    cmpq    %r9, %rax
    jge     .Lzero_tail
    movdqu  %xmm0, (%rcx,%rax,8)    /* hist[b], hist[b+1] = 0 */
    addq    $2, %rax
    jmp     .Lzero_pairs

.Lzero_tail:
    cmpq    %r8, %rax
    jge     .Lzero_done
    movq    $0, (%rcx,%rax,8)       /* last odd element */
    addq    $1, %rax
    jmp     .Lzero_tail

.Lzero_done:
    /* Phase 2: for i in 0..n-1: hist[data[i]]++ , unrolled by 4 */
    xorq    %rax, %rax              /* i = 0 */
    movq    %rdi, %r9
    andq    $-4, %r9                /* r9 = n rounded down to multiple of 4 */

.Lmain4:
    cmpq    %r9, %rax
    jge     .Lmain_tail
    movq    (%rsi,%rax,8), %r10
    addq    $1, (%rcx,%r10,8)
    movq    8(%rsi,%rax,8), %r10
    addq    $1, (%rcx,%r10,8)
    movq    16(%rsi,%rax,8), %r10
    addq    $1, (%rcx,%r10,8)
    movq    24(%rsi,%rax,8), %r10
    addq    $1, (%rcx,%r10,8)
    addq    $4, %rax
    jmp     .Lmain4

.Lmain_tail:
    cmpq    %rdi, %rax
    jge     .Ldone
    movq    (%rsi,%rax,8), %r10
    addq    $1, (%rcx,%r10,8)
    addq    $1, %rax
    jmp     .Lmain_tail

.Ldone:
    ret

    .size   histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
