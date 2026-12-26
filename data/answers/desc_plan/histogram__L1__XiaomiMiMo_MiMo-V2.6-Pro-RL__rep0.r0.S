/* histogram.S
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * System V AMD64:  rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * Phase A: zero hist[0 .. nbins-1] with packed AVX stores (+ 16/8 byte tails).
 * Phase B: for i in 0..n-1: hist[data[i]]++   (scalar, base+index*8 increments)
 *
 * No calls, no stack frame, no callee-saved registers touched.
 */

        .text
        .p2align 4
        .globl  histogram
        .type   histogram, @function
histogram:
        /* ---- Phase A : clear hist -------------------------------------
         * rcx = hist (kept for the whole function)
         * rdx = nbins (consumed here)
         * rax = write pointer, starts at hist[0]
         * ymm0 = all zeros
         */
        vpxor   %ymm0, %ymm0, %ymm0
        movq    %rcx, %rax

.Lzero_vec:                             /* 4 longs (32 bytes) per iteration */
        cmpq    $4, %rdx
        jb      .Lzero_xmm
        vmovdqu %ymm0, (%rax)
        addq    $32, %rax
        subq    $4, %rdx
        jmp     .Lzero_vec

.Lzero_xmm:                             /* at most one 2-long (16 byte) chunk */
        cmpq    $2, %rdx
        jb      .Lzero_gpr
        vmovdqu %xmm0, (%rax)
        addq    $16, %rax
        subq    $2, %rdx

.Lzero_gpr:                             /* the last single long, if any */
        testq   %rdx, %rdx
        jz      .Lzero_done
        movq    $0, (%rax)

.Lzero_done:

        /* ---- Phase B : counting --------------------------------------
         * rdi = n down counter (untouched by Phase A)
         * rsi = data walking pointer (untouched by Phase A)
         * rcx = hist base (unchanged)
         * rax = scratch holding data[i]
         * Exactly 8*nbins bytes of hist were zeroed, and every data value
         * is in [0, nbins-1], so all updates stay inside hist.
         */
        testq   %rdi, %rdi
        jz      .Ldone

.Lloop8:                                /* 8 elements per iteration */
        cmpq    $8, %rdi
        jb      .Lloop1

        movq    (%rsi), %rax
        incq    (%rcx,%rax,8)
        movq    8(%rsi), %rax
        incq    (%rcx,%rax,8)
        movq    16(%rsi), %rax
        incq    (%rcx,%rax,8)
        movq    24(%rsi), %rax
        incq    (%rcx,%rax,8)
        movq    32(%rsi), %rax
        incq    (%rcx,%rax,8)
        movq    40(%rsi), %rax
        incq    (%rcx,%rax,8)
        movq    48(%rsi), %rax
        incq    (%rcx,%rax,8)
        movq    56(%rsi), %rax
        incq    (%rcx,%rax,8)

        addq    $64, %rsi
        subq    $8, %rdi
        jmp     .Lloop8

.Lloop1:                                /* remaining 0..7 elements */
        testq   %rdi, %rdi
        jz      .Ldone
        movq    (%rsi), %rax
        incq    (%rcx,%rax,8)
        addq    $8, %rsi
        decq    %rdi
        jmp     .Lloop1

.Ldone:
        ret

        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
