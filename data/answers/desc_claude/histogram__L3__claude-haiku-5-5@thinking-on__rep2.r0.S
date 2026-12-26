/* void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 arguments:
 *   rdi = n
 *   rsi = data
 *   rdx = nbins
 *   rcx = hist
 */

    .text
    .globl  histogram
    .type   histogram, @function

histogram:
    /* Phase 1: zero hist[0 .. nbins-1] */
    xorl    %r10d, %r10d            /* r10 = bin index */
.Lzero_loop:
    cmpq    %rdx, %r10
    jge     .Lzero_done
    movq    $0, (%rcx,%r10,8)
    incq    %r10
    jmp     .Lzero_loop
.Lzero_done:

    /* Phase 2: for each i in [0, n): hist[data[i]]++ */
    xorl    %r10d, %r10d            /* r10 = element index */
.Lcount_loop:
    cmpq    %rdi, %r10
    jge     .Lcount_done
    movq    (%rsi,%r10,8), %rax     /* rax = data[i] (0 <= value < nbins) */
    incq    (%rcx,%rax,8)           /* hist[value]++ */
    incq    %r10
    jmp     .Lcount_loop
.Lcount_done:

    ret

    .size   histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
