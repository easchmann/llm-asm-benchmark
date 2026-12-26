/*  void histogram(long n, const long *data, long nbins, long *hist);
 *
 *  System V AMD64 ABI:
 *      rdi = n      (number of elements in data)
 *      rsi = data   (pointer to n 64-bit values, all in [0, nbins-1])
 *      rdx = nbins  (number of bins)
 *      rcx = hist   (pointer to nbins 64-bit counters, output only)
 *
 *  Only caller-saved registers are used, so no stack frame is needed.
 *  No other function is called.
 */

        .text
        .globl  histogram
        .type   histogram, @function
        .p2align 4
histogram:
        /* Fast path for a single bin: everything belongs to bin 0. */
        cmpq    $1, %rdx
        jne     .Lgeneral
        movq    %rdi, (%rcx)
        ret

.Lgeneral:
        movq    %rdi, %r9               /* r9 = n                                  */
        movq    %rcx, %r8               /* r8 = hist base (kept for the whole call) */

        /*----------------------------------------------------------------
         * Step 1: histogram must start from all zeroes.
         *         hist[0 .. nbins) = 0
         *   REP STOSQ fills rcx qwords at rdi with rax(=0).
         *----------------------------------------------------------------*/
        xorl    %eax, %eax
        movq    %rdx, %rcx              /* rcx = repeat count = nbins              */
        movq    %r8, %rdi               /* rdi = destination      = hist           */
        cld
        rep stosq

        /*----------------------------------------------------------------
         * Step 2: count.  nr4 = n/4 groups of four data values are handled
         *         by the unrolled loop, the remaining (n & 3) elements by
         *         a scalar tail loop.
         *----------------------------------------------------------------*/
        movq    %r9, %rcx
        movq    %rcx, %rdx
        shrq    $2, %rdx                /* rdx = n / 4   (loop counter)  */
        andq    $3, %rcx                /* rcx = n & 3   (tail length)   */
        testq   %rdx, %rdx
        jz      .Ltail

        /* 4 counters updated per iteration; the four increments are
         * independent, which hides the load/store latency nicely.     */
        .p2align 4
.Lloop4:
        movq    (%rsi),    %rax
        movq    8(%rsi),   %rdi
        movq    16(%rsi),  %r10
        movq    24(%rsi),  %r11

        addq    $1, (%r8,%rax,8)
        addq    $1, (%r8,%rdi,8)
        addq    $1, (%r8,%r10,8)
        addq    $1, (%r8,%r11,8)

        addq    $32, %rsi
        decq    %rdx
        jnz     .Lloop4

        /*--- remaining 0..3 elements -------------------------------*/
.Ltail:
        testq   %rcx, %rcx
        jz      .Ldone

.Ltail_loop:
        movq    (%rsi), %rax
        addq    $1, (%r8,%rax,8)
        addq    $8, %rsi
        decq    %rcx
        jnz     .Ltail_loop

.Ldone:
        ret

        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
