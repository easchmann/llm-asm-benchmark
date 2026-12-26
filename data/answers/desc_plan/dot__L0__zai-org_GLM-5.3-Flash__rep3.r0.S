/*
 * double dot(long n, const double *x, const double *y);
 *
 * System V AMD64: n -> RDI, x -> RSI, y -> RDX, return value -> low 64 bits of XMM0.
 * Uses plain AVX (256-bit) only: no FMA, no AVX-512.
 *
 * Strategy:
 *   - Main loop processes 8 doubles per iteration (two YMM loads per array),
 *     using two independent accumulators (YMM1, YMM2) to shorten the
 *     FP dependency chain.
 *   - Remaining n & 7 elements are handled by a scalar tail loop that
 *     accumulates directly into XMM0.
 *   - The vector partial sums are horizontally reduced into a single double
 *     and folded into XMM0 at the end.
 *   - No callee-saved register is touched; no stack frame is needed.
 */

    .text
    .globl  dot
    .type   dot, @function

dot:
    /* Split n = 8 * (n >> 3) + (n & 7) */
    movq    %rdi, %r8
    movq    %rdi, %r9
    andq    $7, %r9              /* r9 = scalar tail count (n & 7)  */
    shrq    $3, %r8              /* r8 = vector loop iterations (n >> 3) */

    /* Zero the accumulators */
    vxorpd  %ymm1, %ymm1, %ymm1  /* vector accumulator 1 */
    vxorpd  %ymm2, %ymm2, %ymm2  /* vector accumulator 2 */
    vxorpd  %xmm0, %xmm0, %xmm0  /* tail accumulator (also the return register) */

    /* Main vector loop: 8 doubles per iteration */
    testq   %r8, %r8
    jz      .Lreduce

.Lvec_loop:
    vmovupd    (%rsi),   %ymm3
    vmovupd    32(%rsi), %ymm4
    vmulpd     (%rdx),   %ymm3, %ymm3    /* x[i..i+3] * y[i..i+3]   */
    vmulpd     32(%rdx), %ymm4, %ymm4    /* x[i+4..i+7] * y[i+4..i+7] */
    vaddpd     %ymm3, %ymm1, %ymm1
    vaddpd     %ymm4, %ymm2, %ymm2
    addq       $64, %rsi
    addq       $64, %rdx
    decq       %r8
    jnz        .Lvec_loop

.Lreduce:
    /* Horizontal reduction of YMM1/YMM2 into a single scalar in XMM1 */
    vaddpd       %ymm2, %ymm1, %ymm1       /* (a0+b0, a1+b1, a2+b2, a3+b3) */
    vextractf128 $1, %ymm1, %xmm2          /* xmm2 = (a2+b2, a3+b3)        */
    vaddpd       %xmm2, %xmm1, %xmm1       /* lane0 = a0+b0+a2+b2, lane1 = a1+b1+a3+b3 */
    vunpckhpd    %xmm1, %xmm1, %xmm2       /* xmm2 = lane1                 */
    vaddsd       %xmm2, %xmm1, %xmm1       /* xmm1 lane0 = full vector sum */

    /* Scalar tail: up to 7 remaining elements */
    testq        %r9, %r9
    jz           .Ldone
.Ltail_loop:
    vmovsd       (%rsi), %xmm3
    vmulsd       (%rdx), %xmm3, %xmm3
    vaddsd       %xmm3, %xmm0, %xmm0
    addq         $8, %rsi
    addq         $8, %rdx
    decq         %r9
    jnz          .Ltail_loop

.Ldone:
    vaddsd       %xmm1, %xmm0, %xmm0       /* fold vector sum into result */
    vzeroupper
    ret

    .size   dot, .-dot
    .section .note.GNU-stack,"",@progbits
