/*
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64: rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * 1) hist[b] = 0 for all b in [0, nbins)   (hist is undefined on entry)
 * 2) for each element v of data: hist[v]++
 *
 * Every data value is guaranteed to lie in [0, nbins-1], so the
 * addressing hist[8*v] is always in range; no bounds check is needed.
 * Only caller-saved registers are used, so nothing is saved on the stack.
 */

        .text
        .globl histogram
        .type  histogram, @function
histogram:
        movq    %rdi, %r8            /* r8  = n (kept across the clear loop) */
        movq    %rcx, %r9            /* r9  = hist, used for the whole function */
        movq    %rdx, %rcx           /* rcx = nbins = element count to zero  */

        xorl    %eax, %eax           /* rax = 0  (fill value)               */
        movq    %r9, %rdi            /* rdi = destination = hist            */
        cld
        rep     stosq                /* hist[0 .. nbins-1] = 0              */

        leaq    (%rsi,%r8,8), %rdx   /* rdx = end pointer of data           */

        .p2align 4
.Lcount:
        movq    (%rsi), %rax         /* rax = data value (0 .. nbins-1)     */
        incq    (%r9,%rax,8)         /* hist[value]++                       */
        addq    $8, %rsi
        cmpq    %rdx, %rsi
        jb      .Lcount

        ret
        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
