/*
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * System V AMD64 ABI:  rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * Strategy
 *   1) Zero every element of hist:
 *        - a few scalar stores to reach 32-byte alignment,
 *        - 8 x 32 byte AVX stores per loop trip,
 *        - leftovers with 32 byte stores and finally scalar stores.
 *      Ordinary (temporal) stores are used so that the lines stay hot in
 *      cache for the counting phase that follows.
 *
 *   2) Accumulate the histogram:
 *        - 8-way unrolled scalar loop (hist[data[i]]++ has an inherently
 *          random access pattern, so scalar increments are the right unit),
 *        - a second, independent read stream 64 elements ahead issues
 *          PREFETCHT0 for the histogram lines that will be needed next,
 *          which hides the cache-miss latency of large histograms.
 *          The prefetch stream never runs past data+n.
 *
 * Only caller-saved registers are used, so there is no prologue/epilogue
 * register save traffic.
 */

        .text
        .globl  histogram
        .type   histogram, @function
        .p2align 4,,15
histogram:

        movq    %rdi, %r8                 /* r8 = n (kept for phase 2) */

        /* ---------------------------------------------------------------
         * 1) hist[0..nbins-1] = 0
         * --------------------------------------------------------------- */
        movq    %rdx, %rax                /* rax = nbins                  */
        movq    %rcx, %rdi                /* rdi = hist (running pointer) */

        /* k = number of longs to store before rdi is 32-byte aligned */
        movq    %rdi, %rdx
        shrq    $3, %rdx
        andl    $3, %edx                  /* h = (hist/8) mod 4           */
        negl    %edx
        andl    $3, %edx                  /* k = (-h) mod 4               */
        jz      .Lz_aligned
        cmpq    %rax, %rdx                /* k = min(k, nbins)            */
        cmovaq  %rax, %rdx
        subq    %rdx, %rax
.Lz_leader:
        movq    $0, (%rdi)
        addq    $8, %rdi
        decq    %rdx
        jnz     .Lz_leader

.Lz_aligned:
        vpxor   %ymm0, %ymm0, %ymm0

        cmpq    $16, %rax                 /* fewer than 16 longs left?    */
        jb      .Lz_small
        .p2align 4
.Lz_big:                                  /* 16 longs = 128 bytes / trip  */
        vmovdqa %ymm0,   0(%rdi)
        vmovdqa %ymm0,  32(%rdi)
        vmovdqa %ymm0,  64(%rdi)
        vmovdqa %ymm0,  96(%rdi)
        addq    $128, %rdi
        subq    $16, %rax
        cmpq    $16, %rax
        jae     .Lz_big

.Lz_small:                                /* 4 longs = 32 bytes / trip    */
        cmpq    $4, %rax
        jb      .Lz_scalar
.Lz_small_loop:
        vmovdqa %ymm0, (%rdi)
        addq    $32, %rdi
        subq    $4, %rax
        cmpq    $4, %rax
        jae     .Lz_small_loop

.Lz_scalar:
        testq   %rax, %rax
        jz      .Lz_done
.Lz_scalar_loop:                          /* at most 3 iterations         */
        movq    $0, (%rdi)
        addq    $8, %rdi
        decq    %rax
        jnz     .Lz_scalar_loop
.Lz_done:

        /* ---------------------------------------------------------------
         * 2) for i in 0..n-1:  hist[data[i]]++
         * --------------------------------------------------------------- */
        movq    %rcx, %r11                /* r11 = hist                   */
        movq    %r8,  %rdi                /* rdi = elements left          */
        xorl    %r10d, %r10d              /* r10 = prefetches left        */

        movq    %r8, %rax
        subq    $64, %rax                 /* rax = n - 64                 */
        jbe     .Lc_plain                 /* too few elements to prefetch */
        movq    %rax, %r10                /* r10 = n - 64                 */
        leaq    512(%rsi), %r9            /* r9 = data + 64 (prefetch)    */

        .p2align 4
.Lc_pref:
        cmpq    $8, %r10
        jb      .Lc_plain

        /* prefetch the histogram lines of elements i+64 .. i+71         */
        movq      0(%r9), %rax
        prefetcht0 (%r11, %rax, 8)
        movq      8(%r9), %rax
        prefetcht0 (%r11, %rax, 8)
        movq     16(%r9), %rax
        prefetcht0 (%r11, %rax, 8)
        movq     24(%r9), %rax
        prefetcht0 (%r11, %rax, 8)
        movq     32(%r9), %rax
        prefetcht0 (%r11, %rax, 8)
        movq     40(%r9), %rax
        prefetcht0 (%r11, %rax, 8)
        movq     48(%r9), %rax
        prefetcht0 (%r11, %rax, 8)
        movq     56(%r9), %rax
        prefetcht0 (%r11, %rax, 8)
        addq     $64, %r9
        subq     $8, %r10

        /* count 8 elements                                            */
        movq      0(%rsi), %rax
        incq      (%r11, %rax, 8)
        movq      8(%rsi), %rax
        incq      (%r11, %rax, 8)
        movq     16(%rsi), %rax
        incq      (%r11, %rax, 8)
        movq     24(%rsi), %rax
        incq      (%r11, %rax, 8)
        movq     32(%rsi), %rax
        incq      (%r11, %rax, 8)
        movq     40(%rsi), %rax
        incq      (%r11, %rax, 8)
        movq     48(%rsi), %rax
        incq      (%r11, %rax, 8)
        movq     56(%rsi), %rax
        incq      (%r11, %rax, 8)
        addq      $64, %rsi
        subq      $8, %rdi
        jmp       .Lc_pref

        .p2align 4
.Lc_plain:
        cmpq    $8, %rdi
        jb      .Lc_tail

        movq      0(%rsi), %rax
        incq      (%r11, %rax, 8)
        movq      8(%rsi), %rax
        incq      (%r11, %rax, 8)
        movq     16(%rsi), %rax
        incq      (%r11, %rax, 8)
        movq     24(%rsi), %rax
        incq      (%r11, %rax, 8)
        movq     32(%rsi), %rax
        incq      (%r11, %rax, 8)
        movq     40(%rsi), %rax
        incq      (%r11, %rax, 8)
        movq     48(%rsi), %rax
        incq      (%r11, %rax, 8)
        movq     56(%rsi), %rax
        incq      (%r11, %rax, 8)
        addq      $64, %rsi
        subq      $8, %rdi
        jmp       .Lc_plain

.Lc_tail:
        testq   %rdi, %rdi
        jz      .Lc_done
.Lc_tail_loop:                            /* at most 7 iterations         */
        movq    (%rsi), %rax
        incq    (%r11, %rax, 8)
        addq    $8, %rsi
        decq    %rdi
        jnz     .Lc_tail_loop

.Lc_done:
        vzeroupper
        ret
        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
