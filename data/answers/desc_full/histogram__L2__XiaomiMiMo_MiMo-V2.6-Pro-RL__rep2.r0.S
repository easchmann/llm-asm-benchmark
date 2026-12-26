/*
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * System V AMD64 ABI:   rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * Computes hist[b] = number of i with data[i] == b,  0 <= b < nbins.
 *
 * - data contains n 64-bit values, each in [0, nbins-1]
 * - hist contains nbins 64-bit counters, uninitialised on entry (output only)
 * - data and hist do not overlap, n >= 1, nbins >= 1
 *
 * Uses only SSE2/AVX/AVX2 instructions, makes no calls, touches only
 * caller-saved registers, needs no stack frame.
 */

        .text
        .globl  histogram
        .type   histogram, @function
        .p2align 4
histogram:

        /* ----------------------------------------------------------
         * 1) hist[0 .. nbins-1] = 0
         *    r10 = hist + 8*nbins (one past the end)
         *    r8  = store pointer,  r9 = end of the 4-wide region
         * ---------------------------------------------------------- */
        leaq    (%rcx,%rdx,8), %r10        /* r10 = end of hist        */
        movq    %rcx, %r8                  /* r8  = store cursor       */
        movq    %rdx, %r9
        andq    $-4, %r9                   /* nbins & ~3  (>>2 <<2)    */
        leaq    (%rcx,%r9,8), %r9          /* end of full 32-byte part */
        vpxor   %ymm0, %ymm0, %ymm0        /* all-zero vector          */

        cmpq    %r9, %r8                   /* anything vectorisable?   */
        jae     .Lzero_tail
        .p2align 4
.Lzero_vec:
        vmovdqu %ymm0, (%r8)               /* clear 4 counters (32 B)  */
        addq    $32, %r8
        cmpq    %r9, %r8
        jb      .Lzero_vec

.Lzero_tail:                               /* 0..3 counters left       */
        cmpq    %r10, %r8
        jae     .Lzero_done
.Lzero_tail_loop:
        movq    $0, (%r8)
        addq    $8, %r8
        cmpq    %r10, %r8
        jb      .Lzero_tail_loop
.Lzero_done:

        /* ----------------------------------------------------------
         * 2) accumulate the counts
         *    r8 = remaining element count,  r9 = data cursor,
         *    rcx = histogram base
         * ---------------------------------------------------------- */
        movq    %rdi, %r8                  /* countdown                */
        movq    %rsi, %r9                  /* load pointer             */
        cmpq    $4, %r8
        jb      .Lcnt_tail

        .p2align 4
.Lcnt4:
        movq    (%r9),  %rax               /* load 4 values first ...  */
        movq    8(%r9), %rdx
        movq    16(%r9),%rsi
        movq    24(%r9),%rdi
        incq    (%rcx,%rax,8)              /* ... then 4 increments    */
        incq    (%rcx,%rdx,8)
        incq    (%rcx,%rsi,8)
        incq    (%rcx,%rdi,8)
        addq    $32, %r9
        subq    $4, %r8
        cmpq    $4, %r8
        jae     .Lcnt4

.Lcnt_tail:                                /* n mod 4 leftover elements*/
        testq   %r8, %r8
        jz      .Ldone
.Lcnt1:
        movq    (%r9), %rax
        incq    (%rcx,%rax,8)
        addq    $8, %r9
        decq    %r8
        jne     .Lcnt1

.Ldone:
        vzeroupper
        ret

        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
