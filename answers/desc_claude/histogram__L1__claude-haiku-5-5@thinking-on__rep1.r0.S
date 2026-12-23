/*
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 arguments:
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 */

    .text
    .globl histogram
    .type  histogram, @function

histogram:
    /* Save the arguments that rep stosq would clobber. */
    movq    %rdi, %r8               /* r8  = n                */
    movq    %rsi, %r9               /* r9  = data             */
    movq    %rcx, %r10              /* r10 = hist             */

    /* hist[0 .. nbins-1] = 0 */
    movq    %rcx, %rdi              /* dest = hist            */
    movq    %rdx, %rcx              /* count = nbins          */
    xorl    %eax, %eax              /* fill value = 0         */
    cld
    rep stosq

    /* for (i = 0; i < n; i++) hist[data[i]]++; */
    xorl    %eax, %eax              /* i = 0                  */
    testq   %r8, %r8
    jle     .Ldone

.Lloop:
    movq    (%r9,%rax,8), %rcx      /* rcx = data[i]          */
    addq    $1, (%r10,%rcx,8)       /* hist[data[i]] += 1     */
    incq    %rax
    cmpq    %r8, %rax
    jl      .Lloop

.Ldone:
    ret

    .size histogram, .-histogram

    /* Mark the stack as non-executable. */
    .section .note.GNU-stack,"",@progbits
