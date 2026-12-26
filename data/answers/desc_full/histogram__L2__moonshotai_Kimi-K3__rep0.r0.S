/* histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 ABI:
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * Computes: hist[b] = |{ i : data[i] == b }|  for 0 <= b < nbins.
 *
 * All values in data are in [0, nbins-1], so each element indexes
 * directly into hist.  Only caller-saved registers are used.
 */
    .text
    .globl  histogram
    .type   histogram, @function
histogram:
    /* ---- Zero hist[0 .. nbins-1] (SSE2, 8 longs per iteration) ---- */
    pxor    %xmm0, %xmm0            /* xmm0 = 0 */
    xorl    %r8d, %r8d              /* i = 0 */
    movq    %rdx, %r9
    andq    $-8, %r9                /* nbins rounded down to multiple of 8 */
.Lzero_vec:
    cmpq    %r9, %r8
    jae     .Lzero_scalar
    movdqu  %xmm0,   (%rcx,%r8,8)
    movdqu  %xmm0, 16(%rcx,%r8,8)
    movdqu  %xmm0, 32(%rcx,%r8,8)
    movdqu  %xmm0, 48(%rcx,%r8,8)
    addq    $8, %r8
    jmp     .Lzero_vec
.Lzero_scalar:                      /* remaining 0..7 elements */
    cmpq    %rdx, %r8
    jae     .Lzero_done
    movq    $0, (%rcx,%r8,8)
    incq    %r8
    jmp     .Lzero_scalar
.Lzero_done:

    /* ---- Count: hist[data[i]]++ for 0 <= i < n ---- */
    xorl    %r8d, %r8d              /* i = 0 */
    movq    %rdi, %r9
    andq    $-2, %r9                /* n rounded down to even */
.Lcount_2x:
    cmpq    %r9, %r8
    jae     .Lcount_tail
    movq   (%rsi,%r8,8), %rax       /* bin = data[i]   */
    movq  8(%rsi,%r8,8), %r10       /* bin = data[i+1] */
    incq   (%rcx,%rax,8)
    incq   (%rcx,%r10,8)
    addq    $2, %r8
    jmp     .Lcount_2x
.Lcount_tail:                       /* odd leftover element, if any */
    cmpq    %rdi, %r8
    jae     .Ldone
    movq   (%rsi,%r8,8), %rax
    incq   (%rcx,%rax,8)
.Ldone:
    ret
    .size   histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
