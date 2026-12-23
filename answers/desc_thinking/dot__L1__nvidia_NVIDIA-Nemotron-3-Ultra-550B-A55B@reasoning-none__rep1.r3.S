/*
 * double dot(long n, const double *x, const double *y)
 *
 * Computes the dot product of two double-precision vectors x and y of length n.
 * System V AMD64 ABI: n in %rdi, x in %rsi, y in %rdx. Return value in %xmm0.
 * Uses AVX2 (YMM registers) for the main loop and SSE2 for the remainder.
 * Compile with: gcc -O2 -mavx2 -c dot.S
 */

.section .text
.balign 32
.globl dot
.type dot, @function

dot:
    /* Argument registers:
     * %rdi = n (length)
     * %rsi = x (src1)
     * %rdx = y (src2)
     */

    movq    %rdi, %r8             /* %r8 = remaining element count */
    testq   %r8, %r8
    jle     .Lreturn_zero         /* Handle n <= 0 (spec says n >= 1, but safe) */

    /* Zero accumulators (4 YMM registers = 16 doubles per iteration) */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    /* Align x (%rsi) to 32-byte boundary for aligned loads (vmovapd) */
    movq    %rsi, %rax
    andq    $31, %rax             /* %rax = x % 32 */
    testq   %rax, %rax
    jz      .Lmain_vector_loop    /* Already aligned */

    /* Scalar prologue to align x */
    negq    %rax
    shrq    $3, %rax              /* %rax = (32 - (x%32)) / 8 = elements to align */
    cmpq    %r8, %rax
    cmova   %r8, %rax             /* %rax = min(align_count, n) */
    movq    %rax, %rcx            /* %rcx = loop counter */
    testq   %rcx, %rcx
    jz      .Lmain_vector_loop

    vxorpd  %xmm4, %xmm4, %xmm4   /* Scalar accumulator */
.Lscalar_prologue:
    vmovsd  (%rsi), %xmm5
    vmulsd  (%rdx), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar_prologue

    vaddsd  %xmm4, %xmm0, %xmm0   /* Accumulate scalar part into vector sum0 */
    subq    %rax, %r8             /* Decrease remaining count by processed amount */

.Lmain_vector_loop:
    /* %r8 = remaining elements. Process 16 elements (4 YMM regs) per iteration */
    cmpq    $16, %r8
    jb      .Ltail_vector_loop    /* Less than 16 elements remaining */

    /* Load 4 YMM vectors (16 doubles) from x using UNALIGNED loads */
    vmovupd (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmovupd 96(%rsi), %ymm7

    /* Multiply by corresponding y vectors */
    vmulpd  (%rdx), %ymm4, %ymm4
    vmulpd  32(%rdx), %ymm5, %ymm5
    vmulpd  64(%rdx), %ymm6, %ymm6
    vmulpd  96(%rdx), %ymm7, %ymm7

    /* Accumulate into partial sums */
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    $128, %rsi            /* 16 elements * 8 bytes = 128 bytes */
    addq    $128, %rdx
    subq    $16, %r8
    jmp     .Lmain_vector_loop

.Ltail_vector_loop:
    /* Process remaining 8, 4 elements using YMM with UNALIGNED loads */
    cmpq    $8, %r8
    jb      .Lcheck_4

    /* 8 elements (2 YMM) */
    vmovupd (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmulpd  (%rdx), %ymm4, %ymm4
    vmulpd  32(%rdx), %ymm5, %ymm5
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    addq    $64, %rsi
    addq    $64, %rdx
    subq    $8, %r8

.Lcheck_4:
    cmpq    $4, %r8
    jb      .Lscalar_epilogue

    /* 4 elements (1 YMM) */
    vmovupd (%rsi), %ymm4
    vmulpd  (%rdx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %r8

.Lscalar_epilogue:
    /* %r8 = 0, 1, 2, 3 remaining elements */
    testq   %r8, %r8
    jz      .Lhorizontal_sum

    vxorpd  %xmm4, %xmm4, %xmm4
.Lscalar_loop:
    vmovsd  (%rsi), %xmm5
    vmulsd  (%rdx), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r8
    jnz     .Lscalar_loop

    vaddsd  %xmm4, %xmm0, %xmm0

.Lhorizontal_sum:
    /* Sum ymm0, ymm1, ymm2, ymm3 -> single scalar in %xmm0 */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    /* ymm0 now holds 4 partial sums (lanes 0-3). Reduce to scalar. */
    /* Extract high 128 bits (lanes 2,3) to xmm1, add to low 128 bits (lanes 0,1) */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0       /* xmm0 = [sum0+sum2, sum1+sum3] */

    /* Swap the two 64-bit elements in xmm0 and add */
    vpermilpd $1, %xmm0, %xmm1        /* xmm1 = [sum1+sum3, sum0+sum2] */
    vaddsd  %xmm1, %xmm0, %xmm0       /* Low 64 bits = total sum */

    ret

.Lreturn_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret

.size dot, .-dot
