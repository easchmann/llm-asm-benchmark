/* histogram.S
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 * rdi = n, rsi = data, rdx = nbins, rcx = hist
 */

    .text
    .globl histogram
    .type  histogram, @function

histogram:
    /* Save arguments in callee-clobbered scratch registers. */
    movq    %rdi, %r9           /* r9  = n                 */
    movq    %rcx, %r10          /* r10 = hist              */

    /* Zero hist[0..nbins-1] with rep stosq. */
    movq    %r10, %rdi          /* rdi = destination       */
    movq    %rdx, %rcx          /* rcx = nbins (count)     */
    xorl    %eax, %eax          /* rax = 0 (fill value)    */
    rep stosq                   /* DF is clear per the ABI */

    /* for (i = 0; i < n; i++) hist[data[i]]++; */
    xorl    %eax, %eax          /* rax = i = 0             */
.Lloop:
    cmpq    %r9, %rax
    jge     .Ldone
    movq    (%rsi,%rax,8), %rdx /* rdx = data[i]           */
    addq    $1, (%r10,%rdx,8)   /* hist[data[i]]++         */
    incq    %rax
    jmp     .Lloop

.Ldone:
    ret

    .size histogram, .-histogram

    /* Mark the stack as non-executable. */
    .section .note.GNU-stack,"",@progbits
