/* dot(n, x, y) - dot product of two double arrays.
 * double dot(long n, const double *x, const double *y)
 * System V AMD64: n in RDI, x in RSI, y in RDX, result in XMM0.
 * Uses AVX (256-bit) vmulpd/vaddpd for the bulk, scalar SSE tail
 * for n mod 4 elements. No FMA (not permitted), no AVX-512.
 */

    .text
    .globl dot
    .type  dot, @function

dot:
    /* Zero the accumulators:
     * YMM0 = accumulator a0 (also carries the final result in XMM0)
     * YMM1 = accumulator a1 (second independent dependency chain) */
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1

    /* RDI = n.
     * RAX = r = n & 3   (element count of the scalar tail)
     * RCX = k = n >> 2  (number of full 4-double vector iterations) */
    movq    %rdi, %rax
    andq    $3, %rax
    movq    %rdi, %rcx
    shrq    $2, %rcx

    /* ---- Vector part ------------------------------------------------ */

    testq   %rcx, %rcx
    jz      .Ltail_check       /* k == 0: no full vectors, tail only */

    /* If k is odd, run one lone vector iteration first so the
     * remaining trip count is even and can be processed in pairs
     * with two independent accumulators (a0 = YMM0, a1 = YMM1). */
    testq   $1, %rcx
    jz      .Lpairs_ready

    vmovupd (%rsi), %ymm2      /* x[4j..4j+3] (unaligned load) */
    vmovupd (%rdx), %ymm3      /* y[4j..4j+3] (unaligned load) */
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx               /* now even (possibly 0) */

.Lpairs_ready:
    testq   %rcx, %rcx
    jz      .Ltail_check       /* nothing left after the lone iteration */

    /* Two vector iterations per loop body: adds alternate between
     * YMM0 and YMM1 so the vaddpd dependency chains pipeline.
     * Invariant on entry to iteration j: RSI -> x[8j], RDX -> y[8j]. */
.Lpair_loop:
    vmovupd   (%rsi), %ymm2
    vmovupd   (%rdx), %ymm3
    vmulpd    %ymm3, %ymm2, %ymm2
    vaddpd    %ymm2, %ymm0, %ymm0

    vmovupd   32(%rsi), %ymm2
    vmovupd   32(%rdx), %ymm3
    vmulpd    %ymm3, %ymm2, %ymm2
    vaddpd    %ymm2, %ymm1, %ymm1

    addq    $64, %rsi
    addq    $64, %rdx
    subq    $2, %rcx
    jnz     .Lpair_loop

    /* ---- Scalar tail ------------------------------------------------ */

.Ltail_check:
    /* RSI -> x[4k], RDX -> y[4k]; RAX = m = n & 3 elements remain. */
    testq   %rax, %rax
    jz      .Ldone

.Ltail_loop:
    vmovsd  (%rsi), %xmm2      /* x[i] */
    vmulsd  (%rdx), %xmm2, %xmm2   /* x[i] * y[i] */
    vaddsd  %xmm2, %xmm0, %xmm0    /* accumulate into low lane of YMM0 */
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rax
    jnz     .Ltail_loop

.Ldone:
    /* Combine the two vector accumulators: YMM0 += YMM1.
     * The tail contribution (already in the low lane of YMM0) is
     * added in as well; YMM1 is zero when no vectors were processed. */
    vaddpd  %ymm1, %ymm0, %ymm0

    vzeroupper
    ret

    .size dot, .-dot
