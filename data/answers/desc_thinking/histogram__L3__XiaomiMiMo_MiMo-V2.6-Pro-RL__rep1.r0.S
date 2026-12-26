/*
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * System V AMD64 ABI (Linux):
 *      rdi = n      number of elements in data          (>= 1)
 *      rsi = data   input array, every element in [0, nbins-1]
 *      rdx = nbins  number of histogram bins             (>= 1)
 *      rcx = hist   output array of nbins longs (only written)
 *
 * No calls are made.  Only SSE2 is used (for fast bulk clearing of the
 * histogram); everything else is plain x86-64 integer code.
 * All registers used are caller-saved, so no prologue/epilogue is needed.
 */

        .text
        .globl  histogram
        .type   histogram, @function
        .p2align 4,,15
histogram:

        /*--------------------------------------------------------------
         * 1) hist must be cleared, its initial contents are undefined.
         *    Bulk-clear in 32-byte steps with SSE2, finish with scalar
         *    stores for the last 0..3 bins.
         *--------------------------------------------------------------*/
        pxor    %xmm0, %xmm0
        movq    %rcx, %r8              /* r8  = &hist[k]  (running)    */
        movq    %rdx, %r9              /* r9  = bins still to clear    */

.Lzero_bulk:
        cmpq    $4, %r9
        jb      .Lzero_tail
        movdqu  %xmm0, (%r8)           /* 2 x 16 bytes = 4 longs       */
        movdqu  %xmm0, 16(%r8)
        addq    $32, %r8
        subq    $4, %r9
        jmp     .Lzero_bulk

.Lzero_tail:
        testq   %r9, %r9
        jz      .Lcount_begin
        movq    $0, (%r8)
        decq    %r9
        jz      .Lcount_begin
        movq    $0, 8(%r8)
        decq    %r9
        jz      .Lcount_begin
        movq    $0, 16(%r8)

        /*--------------------------------------------------------------
         * 2) Accumulate the counts.
         *    Registers in this phase:
         *        rsi = data pointer        rcx = hist base
         *        rdi = elements left       rax/r8/r10/r11 = values
         *    The 4 values are loaded first so the four independent
         *    read-modify-write chains can be kept in flight.
         *--------------------------------------------------------------*/
.Lcount_begin:
        testq   %rdi, %rdi
        jle     .Lreturn
        cmpq    $4, %rdi
        jb      .Lcount_tail

        .p2align 4,,15
.Lcount_loop:
        movq      (%rsi), %rax
        movq    8(%rsi), %r8
        movq   16(%rsi), %r10
        movq   24(%rsi), %r11

        incq    (%rcx, %rax,  8)       /* hist[value]++                */
        incq    (%rcx, %r8,   8)
        incq    (%rcx, %r10,  8)
        incq    (%rcx, %r11,  8)

        addq    $32, %rsi
        subq    $4, %rdi
        cmpq    $4, %rdi
        jae     .Lcount_loop

        /* 0..3 remaining elements */
.Lcount_tail:
        testq   %rdi, %rdi
        jz      .Lreturn

        .p2align 4,,15
.Lcount_tail_loop:
        movq    (%rsi), %rax
        incq    (%rcx, %rax, 8)
        addq    $8, %rsi
        decq    %rdi
        jnz     .Lcount_tail_loop

.Lreturn:
        ret

        .size   histogram, .-histogram
        .section        .note.GNU-stack,"",@progbits
