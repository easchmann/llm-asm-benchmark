/*
 * dot.S — dot product for x86-64 Linux (System V ABI), GNU assembler, AT&T syntax.
 *
 * double dot(long n, const double *x, const double *y);
 *
 * The reference C loop accumulates strictly sequentially:
 *     s = 0.0; for i: s += x[i] * y[i];
 * Floating-point addition is not associative, so any parallel/partial-sum
 * scheme (multiple vector accumulators, horizontal tree reduction, etc.)
 * rounds in a different order than the reference and can diverge from it.
 * To match the reference result bit-for-bit, this implementation keeps a
 * single scalar accumulator and adds every product in index order.
 *
 * Register usage:
 *   rdi = n, rsi = x, rdx = y
 *   xmm0 = accumulator (caller-saved, holds the return value)
 *   xmm1 = scratch for the current product
 */
    .text
    .p2align 4
    .globl dot
    .type dot, @function
dot:
    /* s = 0.0 */
    xorpd     %xmm0, %xmm0

    /* n is at least 1; loop runs n times. */
    .p2align 4
.Lloop:
    movsd     (%rsi), %xmm1      /* load x[i] */
    mulsd     (%rdx), %xmm1      /* x[i] * y[i] */
    addsd     %xmm1, %xmm0       /* s += x[i] * y[i] */
    add       $8, %rsi
    add       $8, %rdx
    dec       %rdi
    jne       .Lloop

    /* Result is already in %xmm0 (the integer/FP return register). */
    ret

    .size dot, .-dot
