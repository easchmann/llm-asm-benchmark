/*
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 argument registers:
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 */

    .text
    .globl  histogram
    .type   histogram, @function

histogram:
    /* Phase 1: zero hist[0 .. nbins-1] */
    xorl    %eax, %eax              /* b = 0 */
.Lzero_loop:
    cmpq    %rdx, %rax              /* if b >= nbins, done */
    jge     .Lzero_done
    movq    $0, (%rcx,%rax,8)       /* hist[b] = 0 */
    incq    %rax
    jmp     .Lzero_loop
.Lzero_done:

    /* Phase 2: for i in [0, n): hist[data[i]]++ */
    xorl    %eax, %eax              /* i = 0 */
.Lcount_loop:
    cmpq    %rdi, %rax              /* if i >= n, done */
    jge     .Lcount_done
    movq    (%rsi,%rax,8), %r10     /* r10 = data[i] */
    incq    (%rcx,%r10,8)           /* hist[data[i]]++ */
    incq    %rax
    jmp     .Lcount_loop
.Lcount_done:

    ret

    .size   histogram, .-histogram

    /* Non-executable stack marker */
    .section .note.GNU-stack,"",@progbits
