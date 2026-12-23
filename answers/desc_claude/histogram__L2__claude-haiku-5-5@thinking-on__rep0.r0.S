/* void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 arguments:
 *   %rdi = n
 *   %rsi = data
 *   %rdx = nbins
 *   %rcx = hist
 */

    .text
    .globl  histogram
    .type   histogram, @function

histogram:
    /* Phase 1: zero hist[0..nbins-1] */
    xorl    %r8d, %r8d              /* r8 = b = 0 */
.Lzero_loop:
    cmpq    %rdx, %r8
    jge     .Lzero_done
    movq    $0, (%rcx,%r8,8)
    incq    %r8
    jmp     .Lzero_loop
.Lzero_done:

    /* Phase 2: for each i in [0, n): hist[data[i]]++ */
    xorl    %r8d, %r8d              /* r8 = i = 0 */
    testq   %rdi, %rdi
    jle     .Ldone
.Lcount_loop:
    movq    (%rsi,%r8,8), %rax      /* rax = data[i] */
    incq    (%rcx,%rax,8)           /* hist[data[i]]++ */
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lcount_loop
.Ldone:
    ret

    .size   histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
