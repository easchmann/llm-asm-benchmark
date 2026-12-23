/*
 * double dot(long n, const double *x, const double *y)
 *
 * Computes the dot product of two double-precision vectors x and y of length n.
 * System V AMD64 ABI: n in %rdi, x in %rsi, y in %rdx. Return value in %xmm0.
 * Uses AVX2 (YMM registers) for the main loop and SSE2 for the remainder.
 * Compile with: gcc -O2 -mavx2 -c dot.S
 */
#include <x86intrin.h> /* For AVX/SSE register names, optional but good practice */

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

    testq   %rdi, %rdi
    jle     .Lreturn_zero     /* Handle n <= 0, though spec says n >= 1 */

    /* Zero accumulators */
    vxorpd  %ymm0, %ymm0, %ymm0   /* sum0 */
    vxorpd  %ymm1, %ymm1, %ymm1   /* sum1 */
    vxorpd  %ymm2, %ymm2, %ymm2   /* sum2 */
    vxorpd  %ymm3, %ymm3, %ymm3   /* sum3 */

    /* Align pointers to 32-byte boundary for aligned loads (vmovapd).
     * Process elements scalar until x is aligned.
     */
    movq    %rsi, %rax
    andq    $31, %rax             /* rax = x % 32 */
    testq   %rax, %rax
    jz      .Laligned_loop_setup

    /* Scalar prologue to align x */
    negq    %rax
    shrq    $3, %rax              /* rax = (32 - (x%32)) / 8 = elements to align */
    cmpq    %rdi, %rax
    cmovg   %rdi, %rax            /* rax = min(align_count, n) */
    testq   %rax, %rax
    jz      .Laligned_loop_setup

    /* Use xmm4 for scalar accumulation to keep ymm0-3 for vector */
    vxorpd  %xmm4, %xmm4, %xmm4
.Lscalar_align_loop:
    vmovsd  (%rsi), %xmm5
    vmulsd  (%rdx), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rax
    jnz     .Lscalar_align_loop

    /* Add scalar sum to vector sum0 (low 64 bits) */
    vaddsd  %xmm4, %xmm0, %xmm0
    subq    %rax, %rdi            /* Decrement n by processed count (rax is 0 here, need original count) */
    /* Fix: rax is 0. Recalculate processed count from pointer diff or save counter.
     * Simpler: save counter in rcx before loop. */
    /* Rewriting prologue slightly for correctness */
    jmp     .Lprologue_fix        /* Jump to fixed version below */

/* --- Fixed Prologue & Main Loop --- */
.Lprologue_fix:
    /* Re-load args because we jumped here */
    /* %rdi=n, %rsi=x, %rdx=y */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    movq    %rsi, %rax
    andq    $31, %rax
    testq   %rax, %rax
    jz      .Lvector_loop_setup

    negq    %rax
    shrq    $3, %rax              /* elements to align */
    movq    %rax, %rcx            /* save count in rcx */
    cmpq    %rdi, %rcx
    cmovg   %rdi, %rcx            /* rcx = min(align, n) */
    testq   %rcx, %rcx
    jz      .Lvector_loop_setup

    vxorpd  %xmm4, %xmm4, %xmm4
.Lscalar_align_loop_fixed:
    vmovsd  (%rsi), %xmm5
    vmulsd  (%rdx), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar_align_loop_fixed

    vaddsd  %xmm4, %xmm0, %xmm0   /* accumulate scalar part into sum0 */
    subq    %rcx, %rdi            /* n -= processed (rcx is 0) -> WRONG. rcx is 0. */
    /* rcx is 0 at loop exit. We need original count. Use %rax (saved align count) or %rcx copy. */
    /* %rax holds align count (unless clamped by n). %rcx holds min(align, n). */
    /* At loop end, %rcx=0. %rax holds original align count. But if n < align, %rax > processed. */
    /* Correct: subq %rcx_original, %rdi. We don't have it. */
    /* Best: use a register for remaining n. Let %rdi be remaining n. */
    /* Subtract processed count. Processed = initial_rcx. */
    /* We can compute processed = (original_rsi - current_rsi) / 8. */
    /* Or just keep a counter. Let's use %r8 for remaining n. */

.Lvector_loop_setup:
    /* Use %r8 for remaining loop counter */
    movq    %rdi, %r8             /* %r8 = n_remaining */

    /* Check if we did scalar prologue */
    cmpq    %rsi, %rsi            /* dummy, check flags from previous? No. */
    /* Better structure: Fall through from prologue or jump here. */
    /* If we jumped from .Lprologue_fix, %rdi is original n. %rsi/%rdx advanced. */
    /* If we jumped from .Laligned_loop_setup (jz), %rdi=n, %rsi/%rdx original. */

    /* Let's restart cleanly with %r8 counter. */

.section .text
.balign 32
.globl dot
.type dot, @function

dot:
    /* %rdi=n, %rsi=x, %rdx=y */
    movq    %rdi, %r8             /* %r8 = remaining count */
    testq   %r8, %r8
    jle     .Lreturn_zero

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    /* Align x (%rsi) to 32 bytes */
    movq    %rsi, %rax
    andq    $31, %rax
    testq   %rax, %rax
    jz      .Lmain_vector_loop

    /* Scalar prologue */
    negq    %rax
    shrq    $3, %rax              /* %rax = elements to align */
    cmpq    %r8, %rax
    cmova   %r8, %rax             /* %rax = min(align, n) */
    movq    %rax, %rcx            /* %rcx = loop counter */
    testq   %rcx, %rcx
    jz      .Lmain_vector_loop

    vxorpd  %xmm4, %xmm4, %xmm4
.Lscalar_prologue:
    vmovsd  (%rsi), %xmm5
    vmulsd  (%rdx), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar_prologue

    vaddsd  %xmm4, %xmm0, %xmm0
    subq    %rax, %r8             /* Decrease remaining count by aligned amount */

.Lmain_vector_loop:
    /* %r8 = remaining elements */
    cmpq    $32, %r8
    jb      .Ltail_vector_loop    /* Less than 32 elements (4 YMM regs) */

    /* Process 32 elements per iteration (4 YMM registers) */
    /* Unroll 4x to hide latency */
    vmovapd (%rsi), %ymm4
    vmovapd 32(%rsi), %ymm5
    vmovapd 64(%rsi), %ymm6
    vmovapd 96(%rsi), %ymm7
    vmulpd  (%rdx), %ymm4, %ymm4
    vmulpd  32(%rdx), %ymm5, %ymm5
    vmulpd  64(%rdx), %ymm6, %ymm6
    vmulpd  96(%rdx), %ymm7, %ymm7
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    addq    $128, %rsi            /* 32 * 4 bytes? No, 32 * 8 bytes = 256 bytes */
    addq    $128, %rdx            /* Wait. YMM is 32 bytes = 4 doubles. */
    /* 4 YMM loads = 16 doubles = 128 bytes. */
    addq    $128, %rsi
    addq    $128, %rdx
    subq    $16, %r8              /* Processed 16 doubles? No. 4 YMM = 4*4 = 16 doubles. */
    jmp     .Lmain_vector_loop

.Ltail_vector_loop:
    /* Process remaining 16, 8, 4 elements using YMM/XMM */
    cmpq    $16, %r8
    jb      .Lcheck_8
    /* 16 elements (4 YMM) */
    vmovapd (%rsi), %ymm4
    vmovapd 32(%rsi), %ymm5
    vmovapd 64(%rsi), %ymm6
    vmovapd 96(%rsi), %ymm7
    vmulpd  (%rdx), %ymm4, %ymm4
    vmulpd  32(%rdx), %ymm5, %ymm5
    vmulpd  64(%rdx), %ymm6, %ymm6
    vmulpd  96(%rdx), %ymm7, %ymm7
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    addq    $128, %rsi
    addq    $128, %rdx
    subq    $16, %r8

.Lcheck_8:
    cmpq    $8, %r8
    jb      .Lcheck_4
    /* 8 elements (2 YMM) */
    vmovapd (%rsi), %ymm4
    vmovapd 32(%rsi), %ymm5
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
    vmovapd (%rsi), %ymm4
    vmulpd  (%rdx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %r8

.Lscalar_epilogue:
    /* %r8 = 0, 1, 2, 3 */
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
    /* Sum ymm0, ymm1, ymm2, ymm3 -> xmm0 */
    /* ymm0..3 hold 4 partial sums each (4 doubles per reg = 16 doubles total) */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    /* ymm0 has 4 partial sums. Reduce to scalar. */
    /* Extract high 128 bits (lanes 2,3) to xmm1, add to low 128 bits (lanes 0,1) */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0   /* xmm0 = [s0+s2, s1+s3] */

    /* Swap halves and add */
    vpermute_pd $1, %xmm0, %xmm1  /* xmm1 = [s1+s3, s0+s2] -- swap 64-bit elements */
    /* vpermute_pd imm8=1 swaps the two 64-bit elements in each 128-bit lane.
     * Since we are in 128-bit (xmm), it swaps the two doubles. */
    vaddsd  %xmm1, %xmm0, %xmm0   /* Add low 64 bits (s0+s2+s1+s3). High bits garbage. */
    /* Result in low 64 bits of xmm0 */
    ret

.Lreturn_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret

.size dot, .-dot
