/*
 *  void histogram(long n, const long *data, long nbins, long *hist)
 *
 *  System V AMD64 ABI:  %rdi = n, %rsi = data, %rdx = nbins, %rcx = hist
 *
 *  Only caller-saved registers are used, so no prologue/epilogue is needed.
 *  SSE2 only (baseline for x86-64); no AVX-512; no calls.
 */

        .text
        .p2align 4
        .globl  histogram
        .type   histogram, @function
histogram:

        /* ------------------------------------------------------------
         * 1) Zero the output histogram:  hist[0 .. nbins) = 0
         *    %r8  = destination pointer (advances)
         *    %r9  = number of bins still to zero
         * ---------------------------------------------------------- */
        movq    %rcx, %r8           /* r8 = &hist[0]        */
        movq    %rdx, %r9           /* r9 = nbins           */

        cmpq    $4, %r9
        jb      .Lzero_tail         /* less than 4 bins -> tiny tail path */

        pxor    %xmm0, %xmm0        /* %xmm0 = 0 (SSE2) */
.Lzero_vec:
        movdqu  %xmm0, (%r8)        /* hist[i .. i+1] = 0 */
        movdqu  %xmm0, 16(%r8)      /* hist[i+2 .. i+3] = 0 -> 4 longs */
        addq    $32, %r8
        subq    $4, %r9
        cmpq    $4, %r9
        jae     .Lzero_vec

.Lzero_tail:                        /* 0..3 remaining bins */
        testq   %r9, %r9
        jz      .Lzero_done
.Lzero_tail_loop:
        movq    $0, (%r8)
        addq    $8, %r8
        decq    %r9
        jnz     .Lzero_tail_loop
.Lzero_done:

        /* ------------------------------------------------------------
         * 2) hist[data[i]] += 1
         *    %rdi = original n        %r8  = elements still left
         *    %rsi = data pointer (advances)   %rcx = hist base
         * ---------------------------------------------------------- */
        movq    %rdi, %r8           /* r8 = n */

        cmpq    $8, %r8
        jb      .Lacc4

        .p2align 4
.Lacc8:                             /* 8 elements per iteration */
        movq    (%rsi), %rax
        addq    $1, (%rcx,%rax,8)
        movq    8(%rsi), %rax
        addq    $1, (%rcx,%rax,8)
        movq    16(%rsi), %rax
        addq    $1, (%rcx,%rax,8)
        movq    24(%rsi), %rax
        addq    $1, (%rcx,%rax,8)
        movq    32(%rsi), %rax
        addq    $1, (%rcx,%rax,8)
        movq    40(%rsi), %rax
        addq    $1, (%rcx,%rax,8)
        movq    48(%rsi), %rax
        addq    $1, (%rcx,%rax,8)
        movq    56(%rsi), %rax
        addq    $1, (%rcx,%rax,8)
        addq    $64, %rsi
        subq    $8, %r8
        cmpq    $8, %r8
        jae     .Lacc8

.Lacc4:                             /* 4 elements per iteration */
        cmpq    $4, %r8
        jb      .Lacc1
        movq    (%rsi), %rax
        addq    $1, (%rcx,%rax,8)
        movq    8(%rsi), %rax
        addq    $1, (%rcx,%rax,8)
        movq    16(%rsi), %rax
        addq    $1, (%rcx,%rax,8)
        movq    24(%rsi), %rax
        addq    $1, (%rcx,%rax,8)
        addq    $32, %rsi
        subq    $4, %r8

.Lacc1:                             /* 0..3 remaining elements */
        testq   %r8, %r8
        jz      .Ldone
.Lacc1_loop:
        movq    (%rsi), %rax
        addq    $1, (%rcx,%rax,8)
        addq    $8, %rsi
        decq    %r8
        jnz     .Lacc1_loop

.Ldone:
        ret

        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
