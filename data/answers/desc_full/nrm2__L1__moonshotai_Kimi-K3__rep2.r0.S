/* double nrm2(long n, const double *x)
 *
 * Computes sqrt(sum_{i=0}^{n-1} x[i] * x[i]).
 *
 * System V AMD64 ABI:
 *   %rdi = n (long, n >= 1)
 *   %rsi = x (const double *)
 *   result returned in %xmm0
 *
 * Uses AVX (4 doubles per vector, 2 accumulators, 8 elements/iteration).
 * No external function calls; square root via vsqrtsd.
 */

    .text
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    vxorpd  %ymm0, %ymm0, %ymm0       /* accumulator 0 */
    vxorpd  %ymm1, %ymm1, %ymm1       /* accumulator 1 */

    movq    %rdi, %rcx
    shrq    $3, %rcx                  /* number of 8-element blocks */
    jz      .Lremainder

    .p2align 4
.Lloop8:
    vmovupd (%rsi), %ymm2
    vmovupd 32(%rsi), %ymm3
    vmulpd  %ymm2, %ymm2, %ymm2       /* squares */
    vmulpd  %ymm3, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $64, %rsi
    decq    %rcx
    jnz     .Lloop8

.Lremainder:
    movq    %rdi, %rcx
    andq    $7, %rcx                  /* remaining elements: 0..7 */
    testq   $4, %rcx
    jz      .Lhsum
    vmovupd (%rsi), %ymm2             /* handle a tail block of 4 */
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %rsi

.Lhsum:
    vaddpd  %ymm1, %ymm0, %ymm0       /* combine accumulators */
    vextractf128 $1, %ymm0, %xmm1     /* horizontal sum to scalar */
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    andq    $3, %rcx                  /* 0..3 scalar elements left */
    jz      .Lsqrt
.Lscalar:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lscalar

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0       /* return sqrt(s) */
    vzeroupper
    ret
    .size   nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
