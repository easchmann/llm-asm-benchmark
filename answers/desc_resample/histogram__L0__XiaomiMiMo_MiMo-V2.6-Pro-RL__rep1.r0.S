/*
 * histogram(long n, const long *data, long nbins, long *hist)
 *
 *   for (long b = 0; b < nbins; b++) hist[b] = 0;
 *   for (long i = 0; i < n;     i++) hist[data[i]]++;
 *
 * System V AMD64 ABI:   rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * - hist is cleared with 32-byte AVX2 stores when AVX2 (plus OS support)
 *   is available, otherwise with 16-byte SSE2 stores; the remaining 0..3
 *   elements are cleared with scalar stores, so nothing is written outside
 *   hist[0 .. nbins-1].
 * - The counting loop is scalar (AVX-512 scatter would be needed to do
 *   better), 4-way unrolled to cut down loop overhead.
 * - No calls, no AVX-512, works for arbitrary runtime n and nbins.
 */

        .text
        .p2align 4
        .globl  histogram
        .type   histogram, @function
histogram:

        /* ---- register allocation -------------------------------------
         * r8  = n
         * r9  = data
         * r10 = hist
         * rdi = nbins (scratch afterwards)
         * r11 = AVX2 flag (1 = AVX2 path used, 0 = SSE2 path)
         */
        movq    %rdi, %r8
        movq    %rsi, %r9
        movq    %rcx, %r10
        movq    %rdx, %rdi

        /* ---- CPU/OS feature check for AVX2 -------------------------
         * CPUID.1:ECX bit 27 = OSXSAVE, bit 28 = AVX
         * XGETBV -> XCR0 bits 1 (SSE) and 2 (YMM) must be enabled
         * CPUID.7.0:EBX bit 5 = AVX2
         */
        pushq   %rbx                     /* cpuId clobbers rbx        */
        xorl    %r11d, %r11d             /* assume SSE2 only          */
        movl    $1, %eax
        cpuid
        testl   $0x08000000, %ecx        /* OSXSAVE                   */
        jz      .Lno_avx2
        testl   $0x10000000, %ecx        /* AVX                       */
        jz      .Lno_avx2
        xorl    %ecx, %ecx
        xgetbv                           /* XCR0 -> edx:eax           */
        andl    $0x6, %eax
        cmpl    $0x6, %eax
        jne     .Lno_avx2
        movl    $7, %eax
        xorl    %ecx, %ecx
        cpuid
        testl   $0x20, %ebx              /* AVX2                      */
        jz      .Lno_avx2
        movl    $1, %r11d
.Lno_avx2:
        popq    %rbx

        /* ---- clear hist[0 .. nbins-1] -------------------------------
         * rax = number of longs still to clear
         * rsi = write pointer
         */
        movq    %rdi, %rax
        movq    %r10, %rsi

        testl   %r11d, %r11d
        jz      .Lzero_sse

        vpxor   %ymm0, %ymm0, %ymm0
        cmpq    $4, %rax
        jb      .Lzero_tail
.Lzero_avx2:
        vmovdqu %ymm0, (%rsi)
        addq    $32, %rsi
        subq    $4, %rax
        cmpq    $4, %rax
        jae     .Lzero_avx2
        jmp     .Lzero_tail

.Lzero_sse:
        pxor    %xmm0, %xmm0
        cmpq    $2, %rax
        jb      .Lzero_tail
.Lzero_sse_loop:
        movdqu  %xmm0, (%rsi)
        addq    $16, %rsi
        subq    $2, %rax
        cmpq    $2, %rax
        jae     .Lzero_sse_loop

.Lzero_tail:                            /* 0..3 longs left            */
        testq   %rax, %rax
        jz      .Lzero_done
.Lzero_scalar:
        movq    $0, (%rsi)
        addq    $8, %rsi
        decq    %rax
        jnz     .Lzero_scalar
.Lzero_done:

        /* ---- hist[data[i]]++ , 4-way unrolled -----------------------
         * rax = number of elements still to process
         * rdx = current value read from data[]
         */
        movq    %r8, %rax
        cmpq    $4, %rax
        jb      .Lcount_tail
.Lcount4:
        movq    (%r9), %rdx
        incq    (%r10, %rdx, 8)
        movq    8(%r9), %rdx
        incq    (%r10, %rdx, 8)
        movq    16(%r9), %rdx
        incq    (%r10, %rdx, 8)
        movq    24(%r9), %rdx
        incq    (%r10, %rdx, 8)
        addq    $32, %r9
        subq    $4, %rax
        cmpq    $4, %rax
        jae     .Lcount4
.Lcount_tail:
        testq   %rax, %rax
        jz      .Lcount_done
.Lcount1:
        movq    (%r9), %rdx
        incq    (%r10, %rdx, 8)
        addq    $8, %r9
        decq    %rax
        jnz     .Lcount1
.Lcount_done:

        /* ---- clean-up ---------------------------------------------- */
        testl   %r11d, %r11d
        jz      .Lret
        vzeroupper                       /* avoid AVX->SSE penalties  */
.Lret:
        ret

        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
