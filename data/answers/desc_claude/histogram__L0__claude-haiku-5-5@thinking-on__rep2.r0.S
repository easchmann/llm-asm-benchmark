/* histogram.S
 *
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 calling convention:
 *   %rdi = n, %rsi = data, %rdx = nbins, %rcx = hist
 *
 * Uses only caller-saved registers (%rax, %r8), so nothing needs to be
 * preserved. Makes no calls.
 */

        .text
        .globl  histogram
        .type   histogram, @function

histogram:
        /* Phase 1: hist[b] = 0 for b in [0, nbins) */
        xorl    %r8d, %r8d              /* b = 0 */
.Lzero_loop:
        cmpq    %rdx, %r8               /* b < nbins ? */
        jge     .Lzero_done
        movq    $0, (%rcx,%r8,8)        /* hist[b] = 0 */
        incq    %r8
        jmp     .Lzero_loop
.Lzero_done:

        /* Phase 2: for i in [0, n): hist[data[i]]++ */
        xorl    %r8d, %r8d              /* i = 0 */
.Lcount_loop:
        cmpq    %rdi, %r8               /* i < n ? */
        jge     .Lcount_done
        movq    (%rsi,%r8,8), %rax      /* rax = data[i] */
        incq    (%rcx,%rax,8)           /* hist[data[i]]++ */
        incq    %r8
        jmp     .Lcount_loop
.Lcount_done:

        ret

        .size   histogram, .-histogram

        /* Mark the stack as non-executable. */
        .section .note.GNU-stack,"",@progbits
