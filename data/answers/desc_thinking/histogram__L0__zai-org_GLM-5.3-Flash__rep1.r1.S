/*
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 calling convention (AT&T syntax, GNU assembler):
 *   %rdi = n
 *   %rsi = data
 *   %rdx = nbins
 *   %rcx = hist
 *
 * Computes:
 *   for (long b = 0; b < nbins; b++) hist[b] = 0;
 *   for (long i = 0; i < n; i++)     hist[data[i]]++;
 */
    .text
    .globl histogram
    .type  histogram, @function
histogram:
    /* Save arguments that would be clobbered by rep stosq. */
    movq   %rcx, %r10             /* %r10 = hist                    */
    movq   %rdi, %r11             /* %r11 = n                       */

    /* ---- Zero hist[0 .. nbins-1] ---------------------------------- */
    /* rep stosq: %rdi = dest, %rcx = count, %rax = fill value.       */
    movq   %rcx, %rdi             /* %rdi = hist                    */
    movq   %rdx, %rcx             /* %rcx = nbins                   */
    xorl   %eax, %eax             /* %rax = 0                       */
    rep stosq                    /* hist[0 .. nbins-1] = 0         */

    /* ---- Counting pass -------------------------------------------- */
    movq   %rsi, %r9              /* %r9  = data                    */
    movq   %rdx, %rsi             /* %rsi = nbins                   */
    xorl   %eax, %eax             /* %rax = i = 0                   */
    testq  %r11, %r11
    jz     .Ldone

.Lcount:
    movq   (%r9,%rax,8), %rdx     /* %rdx = data[i]  (bin index)    */
    incq   (%r10,%rdx,8)          /* hist[bin]++                    */
    incq   %rax                   /* i++                            */
    cmpq   %r11, %rax             /* i < n ?                        */
    jb     .Lcount

.Ldone:
    ret
    .size histogram, .-histogram
