/*
 * double dot(long n, const double *x, const double *y);
 *
 * System V AMD64 ABI, GNU assembler, AT&T syntax.
 * Args: n in %rdi, x in %rsi, y in %rdx. Result (double) in xmm0.
 *
 * AVX (VEX-encoded) only, no AVX-512, no calls, no stack frame.
 *
 * Structure:
 *   v = n >> 2   full 4-double vectors  -> main loop
 *   t = n & 3    tail elements          -> scalar loop
 *
 * The main loop processes two 4-double vectors per iteration, with two
 * vector accumulators (ymm0/ymm1) alternating so the independent add
 * chains overlap the add latency. %rcx counts down the number of
 * *vectors*, decrementing once per vector processed, so the total
 * number of vectors processed is exactly v. The scalar tail then
 * handles the remaining t elements, and the horizontal reduction of
 * everything lands in xmm0 for the return value.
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

    /* Main loop: %rcx counts remaining vectors; each pass below
     * processes exactly two vectors (or one if an odd vector is
     * left), decrementing %rcx once per vector. */
.Lvec_loop:
    testq   %rcx, %rcx
    jz      .Lfold

    /* vector A -> accumulator ymm0 */
    vmovupd (%rsi), %ymm2
    vmulpd  (%rdx), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jz      .Lfold

    /* vector B -> accumulator ymm1 */
    vmovupd (%rsi), %ymm2
    vmulpd  (%rdx), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jne     .Lvec_loop

.Lfold:
    /* Fold the two accumulator chains. */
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
