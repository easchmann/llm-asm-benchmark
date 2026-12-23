/*
 * double dot(long n, const double *x, const double *y);
 *
 * System V AMD64 ABI, GNU assembler, AT&T syntax.
 * Args: n in %rdi, x in %rsi, y in %rdx. Result (double) in xmm0.
 *
 * AVX (VEX-encoded) only, no AVX-512, no calls, no stack frame.
 * Main loop processes vectors of 4 doubles with two accumulators
 * to overlap the add latency. Everything is VEX-encoded so legacy
 * SSE never executes; vzeroupper avoids returning with upper YMM
 * state. The scalar tail handles the last n mod 4 elements.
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

    /* Main loop: process one 4-element vector per iteration. */
.Lvec_loop:
    testq   %rcx, %rcx
    jz      .Lfold
    vmovupd (%rsi), %ymm2
    vmulpd  (%rdx), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdx
    testq   %rcx, %rcx
    jz      .Lfold
    vmovupd (%rsi), %ymm2
    vmulpd  (%rdx), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jne     .Lvec_loop

.Lfold:
    /* Fold the two accumulator chains (two independent add chains
     * have been alternating into ymm0/ymm1):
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
