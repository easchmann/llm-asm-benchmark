/*
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * System V AMD64 ABI:   %rdi = n, %rsi = data, %rdx = nbins, %rcx = hist
 *
 * hist (nbins 64-bit elements) is cleared first, afterwards every element
 * of data (n 64-bit elements) is counted:  hist[data[i]]++.
 *
 * data[i] is guaranteed to lie in [0, nbins-1], hence no bounds checks are
 * needed.  data and hist do not overlap.
 *
 * Only SSE2/AVX(2) instructions are used, no calls are made and no
 * callee-saved register is touched.
 */

        .text
        .globl  histogram
        .type   histogram, @function
        .p2align 4,,15

histogram:
        movq    %rdi, %r10              /* r10 = n                            */
        movq    %rdx, %r8               /* r8  = nbins                        */
        leaq    (%rsi,%r10,8), %r11     /* r11 = data_end  = data + 8*n       */
        leaq    (%rcx,%r8,8), %r9       /* r9  = hist_end = hist + 8*nbins    */

        /* ---------------- clear the histogram ---------------- */

        vpxor   %ymm0, %ymm0, %ymm0
        movq    %rcx, %rax              /* write pointer                      */
        leaq    -128(%r9), %rdx         /* largest pointer that still allows  */
                                        /* a full 128 byte block              */
        cmpq    %rdx, %rax
        ja      .Lzero_tail

        .p2align 4
.Lzero_block:
        vmovdqu %ymm0, (%rax)
        vmovdqu %ymm0, 32(%rax)
        vmovdqu %ymm0, 64(%rax)
        vmovdqu %ymm0, 96(%rax)
        addq    $128, %rax
        cmpq    %rdx, %rax
        jbe     .Lzero_block

.Lzero_tail:                            /* 0 .. 15 elements left              */
        cmpq    %r9, %rax
        jae     .Lcount_setup
.Lzero_word:
        movq    $0, (%rax)
        addq    $8, %rax
        cmpq    %r9, %rax
        jb      .Lzero_word

        /* ---------------- count the values ---------------- */

.Lcount_setup:
        movq    %r10, %r8
        andq    $-4, %r8                /* r8 = n & ~3  (element count)       */
        leaq    (%rsi,%r8,8), %r8       /* r8 = end of the unrolled part      */
        movq    %rsi, %rdi              /* read pointer                       */
        cmpq    %r8, %rdi
        jae     .Lcount_tail

        .p2align 4
.Lcount_loop:
        movq    (%rdi), %rax            /* load all indices first so that the */
        movq    8(%rdi), %rdx           /* addresses of the four increments   */
        movq    16(%rdi), %r9           /* are known as early as possible     */
        movq    24(%rdi), %r10
        incq    (%rcx,%rax,8)
        incq    (%rcx,%rdx,8)
        incq    (%rcx,%r9,8)
        incq    (%rcx,%r10,8)
        addq    $32, %rdi
        cmpq    %r8, %rdi
        jb      .Lcount_loop

.Lcount_tail:                           /* at most three elements left        */
        cmpq    %r11, %rdi
        jae     .Ldone
        .p2align 4
.Lcount_word:
        movq    (%rdi), %rax
        incq    (%rcx,%rax,8)
        addq    $8, %rdi
        cmpq    %r11, %rdi
        jb      .Lcount_word

.Ldone:
        vzeroupper
        ret

        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
