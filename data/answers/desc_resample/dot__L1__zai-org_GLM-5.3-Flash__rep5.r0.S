/*
 * double dot(long n, const double *x, const double *y)
 *
 * Computes the dot product s = sum_{i=0}^{n-1} x[i]*y[i].
 *
 * System V AMD64 calling convention:
 *   rdi = n
 *   rsi = x
 *   rdx = y
 *   return value in xmm0
 *
 * Uses AVX (256-bit) with two vector accumulators, a 4-wide step,
 * and a scalar tail. Handles any n >= 1 and unaligned pointers.
 */

    .text
    .globl  dot
    .type   dot, @function

dot:
    /* Zero the accumulators */
    vxorpd  %xmm0, %xmm0, %xmm0      /* acc0 (256-bit via AVX) */
    vxorpd  %xmm1, %xmm1, %xmm1      /* acc1 (256-bit via AVX) */

    /* Number of full 8-double blocks */
    movq    %rdi, %rax
    shrq    $3, %rax
    testq   %rax, %rax
    je      .Lrem4

.Lloop8:
    /* 8 doubles per iteration, split into two 4-lane chunks,
       alternating accumulators to hide add/mul latency. */
    vmovupd (%rsi), %ymm2
    vmulpd  (%rdx), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm2
    vmulpd  32(%rdx), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    addq    $64, %rsi
    addq    $64, %rdx
    decq    %rax
    jne     .Lloop8

.Lrem4:
    /* Remaining count: n & 7 */
    movq    %rdi, %rax
    andq    $7, %rax
    cmpq    $4, %rax
    jb      .Lscalar

    /* One more 4-double block */
    vmovupd (%rsi), %ymm2
    vmulpd  (%rdx), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdx
    subl    $4, %eax

.Lscalar:
    /* Up to 3 remaining elements, scalar */
    testl   %eax, %eax
    je      .Lreduce
.Lsloop:
    vmovsd  (%rsi), %xmm2
    vmulsd  (%rdx), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decl    %eax
    jne     .Lsloop

.Lreduce:
    /* Horizontal reduction of the vector accumulators */
    vaddpd  %ymm1, %ymm0, %ymm0         /* merge second accumulator */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0         /* high half + low half */
    vunpckhpd %xmm0, %xmm0, %xmm1       /* xmm1 lane0 = high double */
    vaddsd  %xmm1, %xmm0, %xmm0         /* final sum in xmm0 */
    vzeroupper
    ret

    .size   dot, .-dot
