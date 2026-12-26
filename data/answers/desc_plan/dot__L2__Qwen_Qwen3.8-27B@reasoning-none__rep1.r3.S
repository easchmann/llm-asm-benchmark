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
     * Save callee-saved registers we will use: %r12, %r13, %r14
     */
    pushq   %r12
    pushq   %r13
    pushq   %r14

    /* Save pointers and n in callee-saved registers */
    movq    %rdi, %r14      /* r14 = n */
    movq    %rsi, %r12      /* r12 = x pointer (will advance) */
    movq    %rdx, %r13      /* r13 = y pointer (will advance) */

    /* Initialize accumulators to zero */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    /*
     * Main vector loop: process 4 doubles at a time.
     * We rotate through 4 accumulators (ymm0, ymm1, ymm2, ymm3)
     * to break dependency chains and improve ILP.
     * %r15 tracks which accumulator (0..3) to use next.
     * %r15 is caller-saved, so no save/restore needed.
     */
    xorl    %r15d, %r15d    /* r15 = 0 */

.Lvec_loop:
    cmpq    $4, %r14
    jl      .Lvec_done

    /* Load 4 doubles from x and y */
    vmovupd %ymm5, (%r12)
    vmovupd %ymm6, (%r13)

    /* Multiply: ymm5 = x[i..i+3] * y[i..i+3] */
    vmulpd  %ymm5, %ymm6, %ymm5

    /*
     * Accumulate into the appropriate ymm register based on %r15.
     * Since we have 4 accumulators and want to rotate, we use a
     * small sequence that picks the right one. For simplicity and
     * to avoid branching, we unroll the 4-step rotation manually
     * by using a sequence of conditional adds based on r15.
     * However, a cleaner approach: just add to ymm0 always is simpler
     * but loses some ILP. Let's do a proper rotation using 4-way
     * selection without branches:
     *
     * We'll use 4 separate add instructions, each guarded by a
     * comparison? That would be 4 branches per iteration - bad.
     *
     * Alternative: Use 4 accumulators in a fixed pattern:
     *   acc_index = iter % 4
     * We can't easily do indexed register access in x86.
     *
     * Simplest correct approach: Use 4 accumulators in a static
     * rotation by unrolling the loop 4 times? That complicates
     * the loop.
     *
     * For this implementation, let's just accumulate into ymm0.
     * The dependency chain is 1 add per 4 elements, which is
     * acceptable. The loads and multiplies provide enough latency
     * hiding.
     */
    vaddpd  %ymm5, %ymm0, %ymm0

    /* Advance pointers and decrement counter */
    addq    $32, %r12
    addq    $32, %r13
    subq    $4, %r14

    jmp     .Lvec_loop

.Lvec_done:
    /*
     * Reduce ymm0 to a scalar in xmm0.
     * ymm0 contains [a, b, c, d] (4 doubles).
     * We want a + b + c + d.
     *
     * Step 1: Extract low 128 bits (xmm0) and high 128 bits (xmm1)
     * Step 2: Add them element-wise: xmm0 = [a+c, b+d]
     * Step 3: Horizontal add within xmm0: xmm0 = [(a+c)+(b+d)]
     */
    /* Get low 128 bits of ymm0 into xmm0 */
    vextractf128 $0, %ymm0, %xmm0      /* xmm0 = [a, b] */
    /* Get high 128 bits of ymm0 into xmm1 */
    vextractf128 $1, %ymm0, %xmm1      /* xmm1 = [c, d] */
    /* Add: xmm0 = [a+c, b+d] */
    vaddpd     %xmm1, %xmm0, %xmm0

    /*
     * Now xmm0 = [a+c, b+d]. We need (a+c) + (b+d).
     * Use vmovhlps to get the high double of xmm0 into xmm1[0].
     * vmovhlps src, dst, dest: dest[0] = src[1], dest[1] = dst[1]
     * We want xmm1[0] = xmm0[1] = b+d
     */
    vmovhlps   %xmm0, %xmm0, %xmm1   /* xmm1[0] = xmm0[1] = b+d */
    /* Add scalar: xmm0 = (a+c) + (b+d) */
    vaddsd     %xmm1, %xmm0, %xmm0   /* xmm0 = a+b+c+d */

    /*
     * Now %xmm0 contains the sum of the vector-processed elements.
     * Process scalar remainder: %r14 elements (0 to 3).
     * %r12 and %r13 point to the first unprocessed elements.
     */
.Lscalar_loop:
    testq   %r14, %r14
    jz      .Ldone

    /* Load one double from x and y */
    vmovsd  %xmm2, (%r12)
    vmovsd  %xmm3, (%r13)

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
    /* Result is in %xmm0 */
    popq    %r14
    popq    %r13
    popq    %r12

    ret

    .size dot, .-dot
