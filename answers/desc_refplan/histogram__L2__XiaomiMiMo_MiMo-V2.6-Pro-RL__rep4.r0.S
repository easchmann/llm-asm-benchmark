/*
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * System V AMD64:  rdi = n, rsi = data, rdx = nbins, rcx = hist
 * Caller-saved registers only; no stack frame, no calls.
 */

        .text
        .globl  histogram
        .type   histogram, @function
        .p2align 4
histogram:
        /* -----------------------------------------------------------
         * Pass 1: zero the histogram.
         * hist is "output only", so its old contents are meaningless
         * and must be overwritten before counting.
         * ----------------------------------------------------------- */
        xorl    %eax, %eax              /* b = 0                        */
        cmpq    %rdx, %rax              /* b < nbins ?                  */
        jae     .Lcount_init
.Lclear:
        movq    $0, (%rcx,%rax,8)       /* hist[b] = 0                  */
        addq    $1, %rax
        cmpq    %rdx, %rax
        jb      .Lclear                 /* unsigned compare: sizes > 0  */

        /* -----------------------------------------------------------
         * Pass 2: count.  Every data value is in [0, nbins-1], so
         * hist + 8*value is always a valid element of hist.
         * ----------------------------------------------------------- */
.Lcount_init:
        xorl    %eax, %eax              /* i = 0                        */
        cmpq    %rdi, %rax              /* i < n ?                      */
        jae     .Ldone
.Lcount:
        movq    (%rsi,%rax,8), %r8      /* r8 = data[i]                 */
        incq    (%rcx,%r8,8)            /* hist[data[i]]++              */
        addq    $1, %rax
        cmpq    %rdi, %rax
        jb      .Lcount

.Ldone:
        ret

        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
