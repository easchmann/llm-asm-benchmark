/*
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * x86-64 (System V AMD64 ABI), GNU assembler, AT&T syntax.
 *   rdi = n     rsi = data     rdx = nbins     rcx = hist
 *
 *   for (long b = 0; b < nbins; b++)  hist[b] = 0;
 *   for (long i = 0; i < n; i++)      hist[data[i]]++;
 *
 * Notes:
 *   - hist[] is cleared with 32-byte AVX2 stores (a small scalar tail is
 *     handled with "rep stosq").
 *   - The counting loop is unrolled 8x; each increment is a scalar
 *     read-modify-write (x86-64 has no vector scatter-add).
 *   - When the histogram is bigger than the caches (nbins > 32768, i.e.
 *     hist[] > 256 KB) the same loop additionally issues software prefetches
 *     for the histogram words well ahead of the access stream.
 *   - No callee-saved register is modified, no function is called.
 */

        .text
        .p2align 4
        .globl  histogram
        .type   histogram, @function
histogram:
        movq    %rdi, %r8              /* n     */
        movq    %rsi, %r9              /* data  */
        movq    %rdx, %r10             /* nbins */
        movq    %rcx, %r11             /* hist  */

        /* ------------------------- zero hist[] ------------------------- */
        xorl    %eax, %eax             /* rax = 0 (single stores / stosq) */
        movq    %r11, %rdi             /* rdi = current destination        */
        movq    %r10, %rcx             /* rcx = elements left to clear     */
        cmpq    $4, %rcx
        jb      .Lzero_tail

        vpxor   %ymm0, %ymm0, %ymm0

        /* at most 3 single-word stores to reach 32-byte alignment */
        .p2align 4
.Lzero_align:
        testb   $31, %dil
        jz      .Lzero_vec
        movq    %rax, (%rdi)           /* rax == 0 */
        addq    $8, %rdi
        decq    %rcx
        cmpq    $4, %rcx
        jae     .Lzero_align
        jmp     .Lzero_tail

        .p2align 4
.Lzero_vec:
        vmovdqa %ymm0, (%rdi)          /* four zeroes at a time */
        addq    $32, %rdi
        subq    $4, %rcx
        cmpq    $4, %rcx
        jae     .Lzero_vec

.Lzero_tail:                           /* 0..3 words remain */
        rep     stosq

        /* ---------------- hist[data[i]]++ (main loop) ----------------- */
        movq    %r8, %rdx              /* rdx = n */
        testq   %rdx, %rdx
        jle     .Lreturn
        cmpq    $8, %rdx
        jb      .Lcount_tail

        /* large histogram (working set > caches): use prefetching variant */
        cmpq    $32768, %r10
        jae     .Lcount8_pref

        .p2align 4
.Lcount8:
        movq    (%r9), %rax
        addq    $1, (%r11, %rax, 8)
        movq    8(%r9), %rax
        addq    $1, (%r11, %rax, 8)
        movq    16(%r9), %rax
        addq    $1, (%r11, %rax, 8)
        movq    24(%r9), %rax
        addq    $1, (%r11, %rax, 8)
        movq    32(%r9), %rax
        addq    $1, (%r11, %rax, 8)
        movq    40(%r9), %rax
        addq    $1, (%r11, %rax, 8)
        movq    48(%r9), %rax
        addq    $1, (%r11, %rax, 8)
        movq    56(%r9), %rax
        addq    $1, (%r11, %rax, 8)
        addq    $64, %r9
        subq    $8, %rdx
        cmpq    $8, %rdx
        jae     .Lcount8

.Lcount_end:
        testq   %rdx, %rdx
        je      .Lreturn

.Lcount_tail:                          /* 1..7 elements left */
        movq    (%r9), %rax
        addq    $1, (%r11, %rax, 8)
        addq    $8, %r9
        decq    %rdx
        jne     .Lcount_tail

        .p2align 4
.Lreturn:
        vzeroupper
        ret

        /*
         * Same counting loop, but the histogram words for the elements
         * 128..135 positions ahead are prefetched (they are guaranteed to be
         * inside the data buffer because the loop only uses this code while
         * at least 136 elements are still to be processed).
         */
        .p2align 4
.Lcount8_pref:
        cmpq    $136, %rdx
        jb      .Lpref_skip
        movq    1024(%r9), %rax
        prefetcht0 (%r11, %rax, 8)
        movq    1032(%r9), %rax
        prefetcht0 (%r11, %rax, 8)
        movq    1040(%r9), %rax
        prefetcht0 (%r11, %rax, 8)
        movq    1048(%r9), %rax
        prefetcht0 (%r11, %rax, 8)
        movq    1056(%r9), %rax
        prefetcht0 (%r11, %rax, 8)
        movq    1064(%r9), %rax
        prefetcht0 (%r11, %rax, 8)
        movq    1072(%r9), %rax
        prefetcht0 (%r11, %rax, 8)
        movq    1080(%r9), %rax
        prefetcht0 (%r11, %rax, 8)
.Lpref_skip:
        movq    (%r9), %rax
        addq    $1, (%r11, %rax, 8)
        movq    8(%r9), %rax
        addq    $1, (%r11, %rax, 8)
        movq    16(%r9), %rax
        addq    $1, (%r11, %rax, 8)
        movq    24(%r9), %rax
        addq    $1, (%r11, %rax, 8)
        movq    32(%r9), %rax
        addq    $1, (%r11, %rax, 8)
        movq    40(%r9), %rax
        addq    $1, (%r11, %rax, 8)
        movq    48(%r9), %rax
        addq    $1, (%r11, %rax, 8)
        movq    56(%r9), %rax
        addq    $1, (%r11, %rax, 8)
        addq    $64, %r9
        subq    $8, %rdx
        cmpq    $8, %rdx
        jae     .Lcount8_pref
        jmp     .Lcount_end

        .size   histogram, .-histogram
        .section .note.GNU-stack,"",@progbits
