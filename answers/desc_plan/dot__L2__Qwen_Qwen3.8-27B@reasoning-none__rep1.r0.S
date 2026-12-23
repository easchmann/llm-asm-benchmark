/*
 * double dot(long n, const double *x, const double *y)
 * x86-64, System V ABI, AVX
 */

    .text
    .globl dot
    .type dot, @function

dot:
    /*
     * Arguments:
     *   %rdi = n
     *   %rsi = x
     *   %rdx = y
     *
     * We save callee-saved registers we plan to use: %r12, %r13, %r14
     * (we don't actually need %r15, but let's keep it simple)
     */
    pushq   %r12
    pushq   %r13
    pushq   %r14

    /* Save pointers and n in callee-saved registers */
    movq    %rdi, %r14      /* r14 = n */
    movq    %rsi, %r12      /* r12 = x pointer (will advance) */
    movq    %rdx, %r13      /* r13 = y pointer (will advance) */

    /* Use %r12 and %r13 as current pointers for x and y */
    /* %r14 as remaining count */

    /* Initialize accumulators to zero */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    /*
     * Main vector loop: process 4 doubles at a time
     * Loop while r14 >= 4
     */
.Lvec_loop:
    cmpq    $4, %r14
    jl      .Lvec_done

    /* Load 4 doubles from x and y */
    vmovupd %ymm5, (%r12)
    vmovupd %ymm6, (%r13)

    /* Multiply and accumulate into ymm0 */
    vmulpd  %ymm5, %ymm6, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0

    /* Advance pointers by 32 bytes (4 * 8) */
    addq    $32, %r12
    addq    $32, %r13
    subq    $4, %r14

    /*
     * To break dependency chains, we can cycle through accumulators.
     * However, with only 4 accumulators and this simple loop, let's
     * use a single accumulator for simplicity, or rotate.
     * Let's use 2 accumulators for better ILP.
     * Actually, let's keep it simple with one accumulator first,
     * but the plan said 4. Let me adjust to use 2 for clarity.
     */
    jmp     .Lvec_loop

.Lvec_done:
    /*
     * Now %r12 and %r13 point to the start of the remainder.
     * %r14 is the number of remaining elements (0 to 3).
     *
     * Reduce ymm0 to a scalar in xmm0.
     * ymm0 contains 4 doubles: [d0, d1, d2, d3]
     *
     * Step 1: Extract low and high 128-bit halves
     *   xmm0 = low 128 bits of ymm0 = [d0, d1]
     *   xmm1 = high 128 bits of ymm0 = [d2, d3]
     * Step 2: Add them: xmm0 = [d0+d2, d1+d3]
     * Step 3: Horizontal add: xmm0 = (d0+d2) + (d1+d3)
     */
    vextractf128 %xmm0, %ymm0, 0      /* xmm0 = [d0, d1] */
    vextractf128 %xmm1, %ymm0, 1      /* xmm1 = [d2, d3] */
    vaddpd     %xmm1, %xmm0, %xmm0   /* xmm0 = [d0+d2, d1+d3] */
    /* Now we need to sum the two doubles in xmm0 */
    /* Use movhlps to get the second double */
    vmovhlps   %xmm1, %xmm0, %xmm1   /* xmm1 = [d1+d3, ...] (low 64 bits) */
    vaddsd     %xmm1, %xmm0, %xmm0   /* xmm0 = (d0+d2) + (d1+d3) */

    /*
     * Now %xmm0 contains the sum of the vector-processed elements.
     *
     * Process scalar remainder: %r14 elements (0 to 3)
     * %r12 and %r13 point to the first unprocessed elements.
     */
.Lscalar_loop:
    testq   %r14, %r14
    jz      .Ldone

    /* Load one double from x and y */
    movsd   %xmm2, (%r12)
    movsd   %xmm3, (%r13)

    /* Multiply */
    vmulsd  %xmm2, %xmm3, %xmm2

    /* Add to accumulator */
    vaddsd  %xmm2, %xmm0, %xmm0

    /* Advance pointers and decrement */
    addq    $8, %r12
    addq    $8, %r13
    subq    $1, %r14

    jmp     .Lscalar_loop

.Ldone:
    /*
     * Result is in %xmm0.
     * Restore callee-saved registers.
     */
    popq    %r14
    popq    %r13
    popq    %r12

    /* We need to clear the upper 128 bits of ymm0? No, the return
     * value is in xmm0. But we should make sure the upper part is clean
     * or at least we don't leave ymm0 in an inconsistent state.
     * Since we're returning in xmm0, we can just return.
     * However, to be safe, we can zero the upper part of ymm0.
     */
    vxorpd  %ymm0, %ymm0, %ymm0   /* Optional cleanup, not strictly needed */

    ret

    .size dot, .-dot
