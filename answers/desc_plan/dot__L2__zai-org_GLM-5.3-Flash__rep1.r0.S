/*
 * double dot(long n, const double *x, const double *y);
 *
 * System V AMD64 ABI, GNU assembler, AT&T syntax.
 * Args: n in %rdi, x in %rsi, y in %rdx. Result (double) in xmm0.
 *
 * AVX (VEX-encoded) only, no AVX-512, no calls, no stack frame.
 * Main loop processes 4 doubles per vector, 2 vectors per iteration,
 * with two independent accumulators to overlap the add latency.
 * Everything is VEX-encoded so legacy SSE never executes, and the
 * upper YMM halves are cleared with vzeroupper before returning.
 */

    .text
    .globl  dot
    .type   dot, @function

dot:
    /* rcx = v = n >> 2  (number of full 4-element vectors) */
    movq    %rdi, %rcx
    shrq    $2, %rcx
    /* r8 = t = n & 3   (number of tail elements) */
    movq    %rdi, %r8
    andq    $3, %r8

    /* Zero the two vector accumulators. */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1

    /* Main loop: process pairs of vectors while at least 2 remain. */
    cmpq    $2, %rcx
    jb      . Lone_vector

.Lpair_loop:
    /* vector i:    x[4i..4i+3] * y[4i..4i+3] -> acc0 */
    vmovupd (%rsi), %ymm2
    vmulpd  (%rdx), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    /* vector i+1:  x[4i+4..4i+7] * y[4i+4..4i+7] -> acc1 */
    vmovupd 32(%rsi), %ymm2
    vmulpd  32(%rdx), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    addq    $64, %rsi
    addq    $64, %rdx
    subq    $2, %rcx
    cmpq    $2, %rcx
    jae     .Lpair_loop

.Lone_vector:
    /* Odd leftover vector (rcx == 1). */
    testq   %rcx, %rcx
    jz      .Lfold
    vmovupd (%rsi), %ymm2
    vmulpd  (%rdx), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdx

.Lfold:
    /* Fold the two accumulator chains:
     *   ymm0 = [low0+low1, high0+high1] (both 128-bit halves)
     */
    vaddpd  %ymm1, %ymm0, %ymm0
    /* Add the upper 128-bit half onto the lower half. */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    /* Horizontal reduce to a scalar in xmm0. */
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ltail:
    /* Scalar mop-up of the remaining t = n & 3 elements. */
    testq   %r8, %r8
    jz      .Ldone
.Ltail_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r8
    jne     .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size   dot, .-dot
    .section .note.GNU-stack, "", @progbits
