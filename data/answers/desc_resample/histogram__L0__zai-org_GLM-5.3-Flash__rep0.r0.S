/* histogram.S -- x86-64 GNU assembler, AT&T syntax, System V ABI
 *
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 *   rdi = n        (>= 1)
 *   rsi = data     (n elements, values in [0, nbins-1])
 *   rdx = nbins    (>= 1)
 *   rcx = hist     (nbins elements, output only)
 */

    .text
    .globl  histogram
    .type   histogram, @function

histogram:
    /* ---- save arguments across the rep stosq ---- */
    movq    %rdi, %r10              /* r10 = n (loop counter)          */
    movq    %rcx, %r8               /* r8  = hist base pointer         */
    /* rsi already holds data, and rep stosq does not touch it       */

    /* ---- zero hist[0 .. nbins-1] ---- */
    movq    %rcx, %rdi              /* rdi = hist                      */
    movq    %rdx, %rcx              /* rcx = nbins (qword count)       */
    xorl    %eax, %eax              /* fill value = 0                  */
    rep stosq                       /* repeatedly store qword zeros    */

    /* ---- count: for i in [0, n): hist[data[i]]++ ---- */
    movq    %r10, %rcx              /* rcx = n elements to process     */
.Lcount_loop:
    movq    (%rsi), %rax            /* rax = data[i]                   */
    incq    (%r8,%rax,8)            /* hist[data[i]]++ (64-bit)        */
    addq    $8, %rsi                /* advance to next data element    */
    decq    %rcx
    jne     .Lcount_loop

    ret

    .size   histogram, .-histogram

    /* mark stack as non-executable */
    .section .note.GNU-stack,"",@progbits
