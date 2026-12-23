/* histogram.S
 *
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * System V AMD64 ABI:  n    = %rdi
 *                      data = %rsi
 *                      nbins= %rdx
 *                      hist = %rcx
 *
 * Phase A: hist[k] = 0              for k in [0, nbins)   (AVX2 256-bit stores)
 * Phase B: hist[data[i]] += 1       for i in [0, n)       (scalar, AVX2 has no scatter)
 */

        .file   "histogram.S"
        .text
        .globl  histogram
        .type   histogram, @function
histogram:
        pushq   %rbx                    /* callee-saved: holds hist base in phase B */

        /* ==========================================================
         * Phase A: zero the whole hist array (nbins quadwords)
         *   %rbx = hist base
         *   %r9  = write cursor (starts at hist)
         *   %r8  = nbins / 16        (main loop iterations, 16 longs each)
         *   %rdx = nbins % 16        (longs left for the tail, 0..15)
         *   %ymm0 = all zeros
         * ========================================================== */
        movq    %rcx, %rbx              /* rbx = hist base                 */
        movq    %rdx, %r8
        shrq    $4, %r8                 /* r8 = nbins / 16                 */
        andq    $15, %rdx               /* rdx = nbins % 16                */
        movq    %rcx, %r9               /* r9 = write cursor               */

        vpxor   %ymm0, %ymm0, %ymm0     /* 256-bit all-zero vector         */

        testq   %r8, %r8
        jz      .Lzero_tail
        .p2align 4
.Lzero_main:                            /* 4 ymm stores = 16 longs / iter  */
        vmovdqu %ymm0,   (%r9)
        vmovdqu %ymm0,  32(%r9)
        vmovdqu %ymm0,  64(%r9)
        vmovdqu %ymm0,  96(%r9)
        addq    $128, %r9
        decq    %r8
        jnz     .Lzero_main

.Lzero_tail:                            /* nz = nbins % 16 longs; h <= 15  */
        cmpq    $8, %rdx
        jb      .Lzero_4
        vmovdqu %ymm0,   (%r9)          /* 8 longs (2 ymm)                 */
        vmovdqu %ymm0,  32(%r9)
        addq    $64, %r9
        subq    $8, %rdx
.Lzero_4:
        cmpq    $4, %rdx
        jb      .Lzero_2
        vmovdqu %ymm0,   (%r9)          /* 4 longs (1 ymm)                 */
        addq    $32, %r9
        subq    $4, %rdx
.Lzero_2:
        cmpq    $2, %rdx
        jb      .Lzero_1
        vmovdqu %xmm0,   (%r9)          /* 2 longs (1 xmm)                 */
        addq    $16, %r9
        subq    $2, %rdx
.Lzero_1:
        testq   %rdx, %rdx
        jz      .Lzero_done
        movq    $0,     (%r9)           /* 1 long (64-bit store)           */
.Lzero_done:
        vzeroupper                      /* no dirty upper YMM state left   */

        /* ==========================================================
         * Phase B: hist[data[i]] += 1
         *   %rbx = hist base
         *   %rsi = data read cursor (starts at data)
         *   %r8  = n / 4              (main loop iterations, 4 elements)
         *   %rdi = n % 4              (tail elements, 0..3)
         *   %rax, %rdx = loaded indices; scale 8 addressing into hist
         * ========================================================== */
        movq    %rdi, %r8
        shrq    $2, %r8                 /* r8 = n / 4                      */
        andq    $3, %rdi                /* rdi = n % 4                     */

        testq   %r8, %r8
        jz      .Lcount_tail
        .p2align 4
.Lcount_main:                           /* 4 elements per iteration        */
        movq       (%rsi),    %rax
        movq       8(%rsi),   %rdx      /* load third so it can overlap     */
        incq       (%rbx,%rax,8)
        incq       (%rbx,%rdx,8)
        movq       16(%rsi),  %rax
        movq       24(%rsi),  %rdx
        incq       (%rbx,%rax,8)
        incq       (%rbx,%rdx,8)
        addq       $32, %rsi
        decq       %r8
        jnz        .Lcount_main

.Lcount_tail:                           /* at most 3 leftover elements     */
        testq   %rdi, %rdi
        jz      .Lcount_done
.Lcount_tail_loop:
        movq    (%rsi), %rax
        incq    (%rbx,%rax,8)
        addq    $8, %rsi
        decq    %rdi
        jnz     .Lcount_tail_loop

.Lcount_done:
        popq    %rbx
        ret
        .size   histogram, .-histogram

        .section  .note.GNU-stack,"",@progbits
