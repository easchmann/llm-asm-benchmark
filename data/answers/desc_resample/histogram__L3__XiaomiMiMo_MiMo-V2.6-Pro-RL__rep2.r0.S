/*
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * Count occurrences of every value 0..nbins-1 found in data[], store
 * the result in hist[].  hist is written only by us, so it is cleared
 * first.  NB: data[] values are guaranteed to be in range, so no bounds
 * checking is needed.
 *
 * Strategy:
 *   - zeroing of hist[] is streamed with 128-bit SSE2 stores or 256-bit
 *     AVX2 stores (AVX2 selected with a cached CPUID test),
 *   - the counting is a plain scatter increment, unrolled 8x so that up to
 *     8 independent read-modify-writes are kept in flight,
 *   - for histograms too big to live in L1/L2 the bins are prefetched one
 *     element stream length ahead of the demand stream, which keeps many
 *     cache misses in flight.
 */

    .text
    .p2align 4
    .globl  histogram
    .type   histogram, @function
histogram:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rcx, %r12              /* r12 = hist                    */
    movq    %rdx, %r13              /* r13 = nbins                   */
    leaq    (%rsi, %rdi, 8), %r14   /* r14 = data + n*8 (past end)   */

    /* ---------------------------------------------------------------- *
     *  Zero hist[] : pick AVX2 / SSE2 implementation (cached CPUID test)
     * ---------------------------------------------------------------- */
    movzbl  .Lavx2_flag(%rip), %eax
    cmpl    $1, %eax
    je      .Lzero_avx
    cmpl    $2, %eax
    je      .Lzero_sse

    /* first call: test for AVX2 + OS YMM support */
    xorl    %eax, %eax
    cpuid                           /* EAX = max basic leaf          */
    cmpl    $7, %eax
    jb      .Lno_avx2
    movl    $1, %eax
    cpuid
    movl    %ecx, %eax
    andl    $0x18000000, %eax       /* AVX | OSXSAVE                 */
    cmpl    $0x18000000, %eax
    jne     .Lno_avx2
    xorl    %ecx, %ecx
    xgetbv
    andl    $0x6, %eax              /* XMM | YMM state enabled       */
    cmpl    $0x6, %eax
    jne     .Lno_avx2
    movl    $7, %eax
    xorl    %ecx, %ecx
    cpuid
    btl     $5, %ebx                /* AVX2                          */
    jnc     .Lno_avx2
    movb    $1, .Lavx2_flag(%rip)
    jmp     .Lzero_avx

.Lno_avx2:
    movb    $2, .Lavx2_flag(%rip)
    jmp     .Lzero_sse

    .p2align 4
/* zero 16 bins at a time with AVX2 (4 ymm stores) */
.Lzero_avx:
    vpxor   %ymm0, %ymm0, %ymm0
    movq    %r12, %rdi              /* store cursor                  */
    movq    %r13, %r11              /* remaining bins                */
    jmp     .Lzero_avx_test
.Lzero_avx_body:
    vmovdqu %ymm0,   (%rdi)
    vmovdqu %ymm0, 32(%rdi)
    vmovdqu %ymm0, 64(%rdi)
    vmovdqu %ymm0, 96(%rdi)
    addq    $128, %rdi
    subq    $16, %r11
.Lzero_avx_test:
    cmpq    $16, %r11
    jae     .Lzero_avx_body
    vzeroupper
    jmp     .Lzero_tail

    .p2align 4
/* zero 16 bins at a time with SSE2 (8 xmm stores) */
.Lzero_sse:
    pxor    %xmm0, %xmm0
    movq    %r12, %rdi
    movq    %r13, %r11
    jmp     .Lzero_sse_test
.Lzero_sse_body:
    movdqu  %xmm0,    (%rdi)
    movdqu  %xmm0,  16(%rdi)
    movdqu  %xmm0,  32(%rdi)
    movdqu  %xmm0,  48(%rdi)
    movdqu  %xmm0,  64(%rdi)
    movdqu  %xmm0,  80(%rdi)
    movdqu  %xmm0,  96(%rdi)
    movdqu  %xmm0, 112(%rdi)
    addq    $128, %rdi
    subq    $16, %r11
.Lzero_sse_test:
    cmpq    $16, %r11
    jae     .Lzero_sse_body
    /* fall through */

/* scalar tail: at most 15 bins */
.Lzero_tail:
    testq   %r11, %r11
    jz      .Lzero_done
.Lzero_tail_body:
    movq    $0, (%rdi)
    addq    $8, %rdi
    decq    %r11
    jnz     .Lzero_tail_body

.Lzero_done:
    movq    %r12, %rcx              /* hist base for indexed addressing */
    /* big histogram -> use the prefetching variant                     */
    cmpq    $65536, %r13            /* > 512 KiB of bins                */
    ja      .Lpref_setup

    /* ---------------------------------------------------------------- *
     *  tight loop : 8 read-modify-writes per iteration
     * ---------------------------------------------------------------- */
    .p2align 4
.Ltight_setup:
    leaq    -64(%r14), %r15         /* latest block start (8 elements)  */
.Ltight_loop:
    cmpq    %r15, %rsi
    ja      .Ltight_tail
    movq      0(%rsi), %rax
    movq      8(%rsi), %rbx
    movq     16(%rsi), %rdx
    movq     24(%rsi), %rdi
    movq     32(%rsi), %r8
    movq     40(%rsi), %r9
    movq     48(%rsi), %r10
    movq     56(%rsi), %r11
    incq    (%rcx, %rax, 8)
    incq    (%rcx, %rbx, 8)
    incq    (%rcx, %rdx, 8)
    incq    (%rcx, %rdi, 8)
    incq    (%rcx, %r8 , 8)
    incq    (%rcx, %r9 , 8)
    incq    (%rcx, %r10, 8)
    incq    (%rcx, %r11, 8)
    addq    $64, %rsi
    jmp     .Ltight_loop

    /* ---------------------------------------------------------------- *
     *  prefetching loop : 8 elements per iteration plus 8 bin prefetches
     *  (r15 walks ahead of rsi by 64 elements = 512 bytes)
     * ---------------------------------------------------------------- */
    .p2align 4
.Lpref_setup:
    leaq    512(%rsi), %r15         /* prefetch distance               */
    cmpq    %r14, %r15
    jbe     .Lpref_loop
    movq    %r14, %r15              /* clamp: never prefetch out of data */
.Lpref_loop:
    leaq    64(%r15), %r13
    cmpq    %r14, %r13
    ja      .Ltight_setup           /* out of prefetch room -> do the rest tight */
    movq      0(%rsi), %rax
    movq      8(%rsi), %rbx
    movq     16(%rsi), %rdx
    movq     24(%rsi), %rdi
    movq     32(%rsi), %r8
    movq     40(%rsi), %r9
    movq     48(%rsi), %r10
    movq     56(%rsi), %r11
    incq    (%rcx, %rax, 8)
    incq    (%rcx, %rbx, 8)
    incq    (%rcx, %rdx, 8)
    incq    (%rcx, %rdi, 8)
    incq    (%rcx, %r8 , 8)
    incq    (%rcx, %r9 , 8)
    incq    (%rcx, %r10, 8)
    incq    (%rcx, %r11, 8)
    addq    $64, %rsi

    movq      0(%r15), %r13
    prefetcht0 (%rcx, %r13, 8)
    movq      8(%r15), %r13
    prefetcht0 (%rcx, %r13, 8)
    movq     16(%r15), %r13
    prefetcht0 (%rcx, %r13, 8)
    movq     24(%r15), %r13
    prefetcht0 (%rcx, %r13, 8)
    movq     32(%r15), %r13
    prefetcht0 (%rcx, %r13, 8)
    movq     40(%r15), %r13
    prefetcht0 (%rcx, %r13, 8)
    movq     48(%r15), %r13
    prefetcht0 (%rcx, %r13, 8)
    movq     56(%r15), %r13
    prefetcht0 (%rcx, %r13, 8)
    addq    $64, %r15
    jmp     .Lpref_loop

    /* ---------------------------------------------------------------- *
     *  scalar tail : 0..7 elements
     * ---------------------------------------------------------------- */
    .p2align 4
.Ltight_tail:
    cmpq    %r14, %rsi
    jae     .Ldone
.Ltail_loop:
    movq    (%rsi), %rax
    incq    (%rcx, %rax, 8)
    addq    $8, %rsi
    cmpq    %r14, %rsi
    jb      .Ltail_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   histogram, .-histogram

    /* cached CPUID result: 0 = unknown, 1 = AVX2, 2 = no AVX2         */
    .data
    .p2align 3
.Lavx2_flag:
    .byte   0

    .section .note.GNU-stack,"",@progbits
