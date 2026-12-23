/*
 * dot product implementation using AVX2 and SSE2 instructions.
 * Computes double dot(long n, const double *x, const double *y)
 * following the System V AMD64 ABI calling convention.
 */
.section .text
.balign 16
.globl dot
.type dot, @function

dot:
    /* Prologue: save callee-saved registers we will clobber. */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments:
     *   %rdi = n
     *   %rsi = x (pointer)
     *   %rdx = y (pointer)
     */

    testq   %rdi, %rdi
    jle     .L_return_zero       /* n <= 0 -> return 0.0 (spec says n>=1, but be safe) */

    /* Initialize accumulators to zero.
     * Use YMM registers for AVX2 4-wide DP, XMM for SSE2 2-wide tail. */
    vxorpd  %ymm0, %ymm0, %ymm0   /* ymm0 = sum0 (4 doubles) */
    vxorpd  %ymm1, %ymm1, %ymm1   /* ymm1 = sum1 (4 doubles) */
    vxorpd  %ymm2, %ymm2, %ymm2   /* ymm2 = sum2 (4 doubles) */
    vxorpd  %ymm3, %ymm3, %ymm3   /* ymm3 = sum3 (4 doubles) */

    movq    %rdi, %rax            /* rax = n */
    movq    %rsi, %r10            /* r10 = x pointer */
    movq    %rdx, %r11            /* r11 = y pointer */

    /* Align x pointer to 32-byte boundary for aligned loads.
     * Process up to 3 elements with scalar SSE2 until x is aligned. */
    movq    %r10, %rcx
    andq    $31, %rcx             /* rcx = x % 32 */
    jz      .L_aligned_start

    /* Misaligned: need (32 - rcx) bytes = (4 - rcx/8) doubles to align. */
    shrq    $3, %rcx              /* rcx = misaligned doubles (0..3) */
    subq    $4, %rcx
    negq    %rcx                  /* rcx = number of doubles to align (1..3) */
    cmpq    %rax, %rcx
    cmovg   %rax, %rcx            /* clamp to n */
    testq   %rcx, %rcx
    jz      .L_aligned_start

    /* Scalar alignment loop: 1 double per iteration. */
    vxorpd  %xmm4, %xmm4, %xmm4   /* temporary */
.L_align_loop:
    vmovsd  (%r10), %xmm4         /* load x[i] */
    vmulsd  (%r11), %xmm4, %xmm4  /* x[i] * y[i] */
    vaddsd  %xmm4, %xmm0, %xmm0   /* accumulate into low lane of ymm0 */
    addq    $8, %r10
    addq    $8, %r11
    decq    %rcx
    jnz     .L_align_loop
    subq    %rcx, %rax            /* rax -= processed (rcx is now 0) */
    /* Note: rcx is 0 here, rax holds remaining count */

.L_aligned_start:
    /* At this point:
     *   %rax = remaining elements (multiple of 4 preferably)
     *   %r10 = x (32-byte aligned)
     *   %r11 = y (alignment unknown)
     *   %ymm0 holds scalar accumulation in low lane.
     */
    cmpq    $15, %rax
    jl      .L_tail_vector        /* Less than 16 elements -> go to tail */

    /* Main loop: process 16 elements per iteration (4 x VFMADD231PD). */
    /* Use 4 independent accumulator YMM registers to hide latency. */
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7

    /* r12 = loop counter (iterations of 16 elements) */
    movq    %rax, %r12
    shrq    $4, %r12              /* r12 = n / 16 */
    testq   %r12, %r12
    jz      .L_tail_vector

.L_main_loop_16:
    /* Load 4 vectors from x (aligned) and y (unaligned) */
    vmovapd (%r10), %ymm8         /* x[i..i+3]   */
    vmovupd (%r11), %ymm9         /* y[i..i+3]   */
    vmovapd 32(%r10), %ymm10      /* x[i+4..i+7] */
    vmovupd 32(%r11), %ymm11      /* y[i+4..i+7] */
    vmovapd 64(%r10), %ymm12      /* x[i+8..i+11] */
    vmovupd 64(%r11), %ymm13      /* y[i+8..i+11] */
    vmovapd 96(%r10), %ymm14      /* x[i+12..i+15] */
    vmovupd 96(%r11), %ymm15      /* y[i+12..i+15] */

    /* FMA: acc += x * y */
    vfmadd231pd %ymm8,  %ymm9,  %ymm4
    vfmadd231pd %ymm10, %ymm11, %ymm5
    vfmadd231pd %ymm12, %ymm13, %ymm6
    vfmadd231pd %ymm14, %ymm15, %ymm7

    addq    $128, %r10            /* advance pointers by 16 doubles = 128 bytes */
    addq    $128, %r11
    decq    %r12
    jnz     .L_main_loop_16

    /* Reduce 4 YMM accumulators into ymm0 */
    vaddpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm6, %ymm4, %ymm4
    vaddpd  %ymm7, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0   /* add to scalar accumulation in ymm0 */

    /* Remaining elements after 16x loop */
    movq    %rax, %rcx
    andq    $15, %rcx             /* rcx = n % 16 */
    testq   %rcx, %rcx
    jz      .L_final_reduce

.L_tail_vector:
    /* Process remaining 0-15 elements in chunks of 4 (YMM) then 2 (XMM) then 1 (XMM) */
    cmpq    $3, %rax
    jl      .L_tail_scalar        /* 0-3 elements left */

    /* Process 4-element chunks using YMM (unaligned load for y) */
    movq    %rax, %r12
    shrq    $2, %r12              /* r12 = count / 4 */
    testq   %r12, %r12
    jz      .L_tail_sse2

.L_tail_avx_loop:
    vmovapd (%r10), %ymm4         /* x (aligned) */
    vmovupd (%r11), %ymm5         /* y (unaligned) */
    vfmadd231pd %ymm4, %ymm5, %ymm0
    addq    $32, %r10
    addq    $32, %r11
    decq    %r12
    jnz     .L_tail_avx_loop

.L_tail_sse2:
    /* Process remaining 0-3 elements in pairs using XMM */
    movq    %rax, %rcx
    andq    $3, %rcx              /* rcx = remaining % 4 */
    shrq    $1, %rcx              /* rcx = pairs remaining (0 or 1) */
    testq   %rcx, %rcx
    jz      .L_tail_scalar_check

.L_tail_sse2_loop:
    vmovapd (%r10), %xmm4         /* x (aligned, 2 doubles) */
    vmovupd (%r11), %xmm5         /* y (unaligned, 2 doubles) */
    vfmadd231pd %xmm4, %xmm5, %xmm0
    addq    $16, %r10
    addq    $16, %r11
    decq    %rcx
    jnz     .L_tail_sse2_loop

.L_tail_scalar_check:
    /* Check for final single element */
    testq   $1, %rax
    jz      .L_final_reduce

.L_tail_scalar:
    /* Process final single element */
    vmovsd  (%r10), %xmm4
    vmulsd  (%r11), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

.L_final_reduce:
    /* Horizontal sum of ymm0 (4 doubles) -> xmm0[0] */
    /* ymm0 = [a3, a2, a1, a0] (high to low) */
    vextractf128 $1, %ymm0, %xmm1     /* xmm1 = [a3, a2] */
    vaddpd  %xmm1, %xmm0, %xmm0       /* xmm0 = [a1+a3, a0+a2] */
    vperm2f128 $1, %ymm0, %ymm0, %ymm1 /* not needed, use shufpd */
    /* Better: haddpd or shuffle + add */
    vhaddpd %xmm0, %xmm0, %xmm0       /* xmm0 = [a0+a2+a1+a3, a0+a2+a1+a3] */
    /* Result is in low qword of xmm0 */

    /* Return value in xmm0 per ABI */
    vmovsd  %xmm0, %xmm0              /* ensure clean upper bits (not strictly needed) */

.L_epilogue:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.L_return_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    jmp     .L_epilogue

.size dot, .-dot
