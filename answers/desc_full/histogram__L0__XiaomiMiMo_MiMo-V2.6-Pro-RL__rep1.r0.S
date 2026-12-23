/* histogram -- x86-64 Linux, System V AMD64 ABI, GNU assembler (AT&T syntax)
 *
 *   void histogram(long n, const long *data, long nbins, long *hist);
 *
 *   rdi = n      number of data elements (>= 1)
 *   rsi = data   input array of n qwords, each value in [0, nbins-1]
 *   rdx = nbins  number of histogram bins (>= 1)
 *   rcx = hist   output array of nbins qwords
 *
 * The function is a leaf: it makes no calls, uses no stack, and touches
 * only caller-saved registers, so no prologue/epilogue is required.
 */

        .text
        .globl  histogram
        .type   histogram, @function
        .p2align 4
histogram:
        /* Keep the arguments we still need in registers that survive the
           zeroing loop. */
        movq    %rdi, %r8           /* r8  = n     */
        movq    %rsi, %r9           /* r9  = data  */
        movq    %rcx, %r11          /* r11 = hist  */

        /* --------------------------------------------------------------
         * 1) Zero the histogram:  hist[b] = 0 for b in [0, nbins)
         * -------------------------------------------------------------- */
        movq    %r11, %rax          /* rax = write cursor            */
        movq    %rdx, %rdi          /* rdi = qwords left             */
        movq    %rdi, %rcx
        shrq    $2, %rcx            /* rcx = nbins / 4 vector trips  */
        je      .Lzero_tail
        vpxor   %ymm0, %ymm0, %ymm0
        .p2align 4
.Lzero_vec:
        vmovdqu %ymm0, (%rax)       /* 4 qwords (32 bytes) per store */
        addq    $32, %rax
        decq    %rcx
        jne     .Lzero_vec
.Lzero_tail:
        andq    $3, %rdi            /* nbins % 4 leftover qwords     */
        je      .Lzero_done
.Lzero_word:
        movq    $0, (%rax)
        addq    $8, %rax
        decq    %rdi
        jne     .Lzero_word
.Lzero_done:

        /* --------------------------------------------------------------
         * 2) Counting pass:  hist[data[i]]++  for i in [0, n)
         *    Scalar increments (no AVX2 scatter exists), unrolled x4 so
         *    the four loads can be issued before the read-modify-writes.
         * -------------------------------------------------------------- */
        movq    %r8, %rdx           /* rdx = elements left           */
        testq   %rdx, %rdx
        jle     .Ldone
        cmpq    $4, %rdx
        jb      .Ltail
        .p2align 4
.Lloop4:
        movq    (%r9),      %rax
        movq    8(%r9),     %rcx
        movq    16(%r9),    %rdi
        movq    24(%r9),    %rsi
        addq    $32, %r9
        incq    (%r11, %rax, 8)
        incq    (%r11, %rcx, 8)
        incq    (%r11, %rdi, 8)
        incq    (%r11, %rsi, 8)
        subq    $4, %rdx
        cmpq    $4, %rdx
        jae     .Lloop4
        testq   %rdx, %rdx
        je      .Ldone
        .p2align 4
.Ltail:                             /* 1..3 remaining elements       */
        movq    (%r9), %rax
        addq    $1, (%r11, %rax, 8)
        addq    $8, %r9
        decq    %rdx
        jne     .Ltail
.Ldone:
        ret

        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
