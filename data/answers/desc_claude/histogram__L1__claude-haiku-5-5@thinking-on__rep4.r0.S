/* histogram.S
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 * SysV AMD64 arguments:
 *   %rdi = n
 *   %rsi = data
 *   %rdx = nbins
 *   %rcx = hist
 */

    .text
    .globl  histogram
    .type   histogram, @function

histogram:
    /* Save arguments in caller-saved registers that rep stosq won't clobber */
    movq    %rdi, %r8           /* r8  = n                */
    movq    %rsi, %r9           /* r9  = data             */
    movq    %rcx, %r10          /* r10 = hist             */

    /* hist[0 .. nbins-1] = 0 */
    movq    %rdx, %rcx          /* rcx = nbins (count)    */
    movq    %r10, %rdi          /* rdi = hist (dest)      */
    xorl    %eax, %eax          /* rax = 0 (fill value)   */
    rep stosq                   /* clobbers rdi, rcx      */

    /* for (i = 0; i < n; i++) hist[data[i]]++; */
    xorl    %eax, %eax          /* rax = i = 0            */
.Lloop:
    cmpq    %r8, %rax           /* i < n ?                */
    jge     .Ldone
    movq    (%r9,%rax,8), %rdx  /* rdx = data[i]          */
    incq    (%r10,%rdx,8)       /* hist[data[i]] += 1     */
    incq    %rax                /* i++                    */
    jmp     .Lloop

.Ldone:
    ret

    .size   histogram, .-histogram

    /* Non-executable stack marker */
    .section .note.GNU-stack,"",@progbits
