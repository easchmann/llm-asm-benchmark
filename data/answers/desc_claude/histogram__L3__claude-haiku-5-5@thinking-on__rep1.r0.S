/* histogram.S
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * System V AMD64 ABI:
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 */

    .text
    .globl  histogram
    .type   histogram, @function

histogram:
    /* Save arguments in registers that rep stosq does not clobber. */
    movq    %rdi, %r8               /* r8 = n */
    movq    %rcx, %r9               /* r9 = hist */

    /* Zero hist[0 .. nbins-1]: rdi = dest, rcx = count, rax = 0 */
    movq    %r9, %rdi
    movq    %rdx, %rcx              /* rcx = nbins (>= 1) */
    xorl    %eax, %eax
    rep stosq                       /* direction flag is clear per ABI */

    /* Count: for i in [0, n): hist[data[i]]++ */
    testq   %r8, %r8
    jle     .Ldone
    xorl    %eax, %eax              /* i = 0 */
.Lloop:
    movq    (%rsi,%rax,8), %rdx     /* v = data[i] */
    incq    (%r9,%rdx,8)            /* hist[v]++ */
    incq    %rax
    cmpq    %r8, %rax
    jl      .Lloop

.Ldone:
    ret

    .size   histogram, .-histogram

    /* Non-executable stack marker. */
    .section .note.GNU-stack,"",@progbits
