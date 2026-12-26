/* void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 calling convention:
 *   rdi = n        (number of elements in data)
 *   rsi = data     (pointer to input values, each in [0, nbins-1])
 *   rdx = nbins    (number of bins)
 *   rcx = hist     (pointer to output histogram, contents undefined)
 *
 * Clobbers: rax, rcx, rdx, rdi, rsi, r8-r11 (all caller-saved).
 */

    .text
    .globl histogram
    .type  histogram, @function

histogram:
    /* Stash the arguments we need later in callee-unsafe-but-fine
       scratch registers (they are all caller-saved here).            */
    movq    %rdi, %r9               /* r9  = n                        */
    movq    %rsi, %r10              /* r10 = data                     */
    movq    %rcx, %r8               /* r8  = hist                     */

    /* ---- Zero the histogram: hist[0..nbins-1] = 0 ---------------- */
    xorl    %eax, %eax              /* value to store                 */
    movq    %rcx, %rdi              /* rdi = hist (dest for rep stos) */
    movq    %rdx, %rcx              /* rcx = nbins (count for stosq)  */
    cld                             /* ensure forward direction       */
    rep stosq                       /* zero nbins quadwords           */

    /* ---- Restore loop state -------------------------------------- */
    movq    %r9,  %rdi              /* rdi = n (element counter)      */
    movq    %r10, %rsi              /* rsi = data (walking pointer)   */
    movq    %r8,  %rcx              /* rcx = hist (base pointer)      */

    /* ---- Main loop: hist[data[i]]++ ------------------------------- */
.Lloop:
    movq    (%rsi), %rax            /* rax = data[i] (bin index)      */
    incq    (%rcx,%rax,8)           /* hist[data[i]]++                */
    addq    $8, %rsi                /* advance to next element        */
    decq    %rdi                    /* --i                            */
    jne     .Lloop                  /* loop while i != 0              */

    ret

    .size histogram, .-histogram
