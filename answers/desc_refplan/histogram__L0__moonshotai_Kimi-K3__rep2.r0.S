/* call-id: 599316 */
/*
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 arguments:
 *   rdi = n
 *   rsi = data
 *   rdx = nbins
 *   rcx = hist
 *
 * Register usage:
 *   rax = loop index (over bins, then over data)
 *   r8  = current data value
 * Only caller-saved registers are used.
 */

        .text
        .globl  histogram
        .type   histogram, @function
histogram:
        /* for (b = 0; b < nbins; b++) hist[b] = 0; */
        xorl    %eax, %eax              /* b = 0 */
.Lclear_loop:
        cmpq    %rdx, %rax              /* b - nbins */
        jge     .Lclear_done
        movq    $0, (%rcx,%rax,8)       /* hist[b] = 0 */
        incq    %rax
        jmp     .Lclear_loop
.Lclear_done:

        /* for (i = 0; i < n; i++) hist[data[i]]++; */
        xorl    %eax, %eax              /* i = 0 */
.Lcount_loop:
        cmpq    %rdi, %rax              /* i - n */
        jge     .Ldone
        movq    (%rsi,%rax,8), %r8      /* r8 = data[i], 0 <= r8 < nbins */
        incq    (%rcx,%r8,8)            /* hist[data[i]]++ */
        incq    %rax
        jmp     .Lcount_loop
.Ldone:
        ret
        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
