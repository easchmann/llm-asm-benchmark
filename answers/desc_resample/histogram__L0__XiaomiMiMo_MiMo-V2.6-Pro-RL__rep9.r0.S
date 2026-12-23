/* histogram.S -- histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 ABI, GNU assembler (AT&T syntax), leaf function,
 * no stack usage, no callee-saved registers touched.
 */

        .text
        .p2align 4
        .globl  histogram
        .type   histogram, @function
histogram:
        /* Arguments:
         *   rdi = n      (number of elements in data)
         *   rsi = data   (pointer to n 64-bit values, all in [0, nbins-1])
         *   rdx = nbins  (number of bins)
         *   rcx = hist   (output array, nbins 64-bit elements)
         */

        movq    %rsi, %r10                   /* r10 = data pointer           */
        leaq    (%rsi, %rdi, 8), %r11        /* r11 = one past last element  */
        movq    %rcx, %r8                    /* r8  = hist pointer           */

        /*--------------------------------------------------------------*
         * 1. Zero hist[0 .. nbins-1]                                   *
         *--------------------------------------------------------------*/
        xorl    %eax, %eax                   /* rax = 0 (stosq source)    */
        movq    %rcx, %rdi                   /* rdi = hist (stosq dest)   */
        movq    %rdx, %rcx                   /* rcx = nbins (count)       */
        cmpq    $8, %rcx
        jb      .Lzero_small
        rep     stosq                        /* fast, exactly nbins qwords */
        jmp     .Lcount
        .p2align 4
.Lzero_small:                                /* tiny nbins: plain loop     */
        testq   %rcx, %rcx
        jz      .Lcount
.Lzero_small_loop:
        movq    %rax, (%rdi)                 /* zero one bin              */
        addq    $8, %rdi
        decq    %rcx
        jnz     .Lzero_small_loop

        /*--------------------------------------------------------------*
         * 2. hist[data[i]]++                                          *
         *                                                            *
         * Up to 3 leading elements are handled by a scalar loop, the  *
         * rest is processed 4 elements at a time (order is irrelevant*
         * because increments commute).                                *
         *--------------------------------------------------------------*/
.Lcount:
        movq    %r11, %rcx
        subq    %r10, %rcx                   /* 8*n bytes                  */
        shrq    $3, %rcx                     /* n elements                 */
        movq    %rcx, %r9
        andl    $3, %r9d                     /* n % 4  => tail count (0-3) */
        shrq    $2, %rcx                     /* n / 4  => group count      */

        testq   %r9, %r9
        jz      .Lcount4
        .p2align 4
.Lcount1:                                    /* tail: single element loop  */
        movq    (%r10), %rax
        addq    $8, %r10
        addq    $1, (%r8, %rax, 8)           /* hist[idx]++               */
        decq    %r9
        jnz     .Lcount1

.Lcount4:
        testq   %rcx, %rcx
        jz      .Ldone
        .p2align 4
.Lcount4_loop:                               /* 4 independent increments   */
        addq    $32, %r10                    /* bump base early: lets the  */
                                            /* next iteration start fast  */
        movq    -32(%r10), %rax
        movq    -24(%r10), %rdx
        movq    -16(%r10), %rsi
        movq    -8(%r10), %rdi
        addq    $1, (%r8, %rax, 8)
        addq    $1, (%r8, %rdx, 8)
        addq    $1, (%r8, %rsi, 8)
        addq    $1, (%r8, %rdi, 8)
        decq    %rcx
        jnz     .Lcount4_loop

.Ldone:
        ret

        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
