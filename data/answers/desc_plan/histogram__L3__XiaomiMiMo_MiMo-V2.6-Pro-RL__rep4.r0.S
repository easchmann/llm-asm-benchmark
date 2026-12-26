/* histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 ABI:
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * Pass 1: zero all nbins entries of hist (4 longs per AVX store + scalar tail).
 * Pass 2: walk data, increment hist[data[i]] (4-way unrolled scalar + tail).
 */

        .text
        .globl  histogram
        .type   histogram, @function

histogram:
        /* ---------------- Pass 1: zero hist ---------------- */
        vpxor   %ymm0, %ymm0, %ymm0          /* ymm0 = 4 zero longs */

        movq    %rcx, %r8                    /* write pointer = hist      */
        movq    %rdx, %rax
        shrq    $2, %rax                     /* vec_count = nbins / 4     */
        testq   %rax, %rax
        jz      .Lzero_tail

.Lzero_vec:
        vmovdqu %ymm0, (%r8)                 /* 4 bins per store          */
        addq    $32, %r8
        decq    %rax
        jnz     .Lzero_vec

.Lzero_tail:
        movq    %rdx, %rax
        andq    $3, %rax                     /* rem = nbins % 4  (0..3)   */
        testq   %rax, %rax
        jz      .Lzero_done

.Lzero_scalar:
        movq    $0, (%r8)
        addq    $8, %r8
        decq    %rax
        jnz     .Lzero_scalar

.Lzero_done:
        /* ---------------- Pass 2: count data ---------------- */
        leaq    (%rsi,%rdi,8), %r8            /* end = data + 8*n          */
        movq    %rdi, %rdx
        shrq    $2, %rdx                      /* groups of 4 elements      */
        testq   %rdx, %rdx
        jz      .Lcount_tail

.Lcount_group:
        movq    (%rsi), %rax
        incq    (%rcx,%rax,8)
        movq    8(%rsi), %r9
        incq    (%rcx,%r9,8)
        movq    16(%rsi), %r10
        incq    (%rcx,%r10,8)
        movq    24(%rsi), %r11
        incq    (%rcx,%r11,8)
        addq    $32, %rsi
        decq    %rdx
        jnz     .Lcount_group

.Lcount_tail:
        cmpq    %r8, %rsi
        jae     .Ldone
.Lcount_scalar:
        movq    (%rsi), %rax
        incq    (%rcx,%rax,8)
        addq    $8, %rsi
        cmpq    %r8, %rsi
        jb      .Lcount_scalar

.Ldone:
        vzeroupper
        ret

        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
