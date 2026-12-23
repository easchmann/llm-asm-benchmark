/*
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * A: m x m unit lower triangular (row-major). Only elements A[k][i] for k > i
 *    are accessed. Diagonal is implicitly 1. Other entries are ignored.
 * B: m x n matrix (row-major), input and output.
 *
 * Computation per row i (increasing order):
 *   for each column j:
 *       B[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
 *
 * Implementation notes:
 * - The algorithm reads B rows from bottom (m-1) up to 0, maintaining in YMM
 *   registers the accumulated sum for the current row i (which corresponds to
 *   the contribution from rows k > i). When moving from row k to row k-1,
 *   the outer product A[k][i] * B[k][:] is added to the accumulator for
 *   all i < k. This is done efficiently with vector fused multiply-add.
 * - Uses AVX2 (256-bit YMM, 4 doubles per vector). Falls back to scalar for
 *   remainder columns.
 * - Registers used (caller-saved allowed):
 *       rdi: m, rsi: n, rdx: alpha (not used directly), rcx: A, r8: B
 *       r9 : base pointer to B (B[0])
 *       r10: stride_A = m*8, r11: stride_B = n*8
 *       r12: n (columns), r13: m (rows)
 *       r14: pointer to current A row (A[k]), r15: pointer to current B row (B[k])
 *       rbx: column index j (scalar loop)
 *       ymm0: broadcast alpha
 *       ymm1-ymm8: accumulators for up to 8 rows (i = k-1 ... k-8)
 *       ymm9: vector of 4 elements from B[k] (reused)
 *       ymm10-ymm13: temporaries for A[k][i] broadcast and products
 */
.section .text
.global trmm
.type trmm, @function
.align 32

trmm:
    /* Prologue: save callee-saved registers we will use */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments:
     *  rdi = m (rows of A, rows of B)
     *  rsi = n (cols of B)
     *  rdx = alpha (double, passed in xmm0)
     *  rcx = A (const double*)
     *  r8  = B (double*)
     */

    movq    %rdi, %r13            /* r13 = m */
    movq    %rsi, %r12            /* r12 = n */
    movq    %rcx, %r14            /* r14 = A (will become A[k] pointer) */
    movq    %r8,  %r15            /* r15 = B (will become B[k] pointer) */
    movq    %r8,  %r9             /* r9 = base B (B[0]) */

    /* Compute strides in bytes */
    leaq    (%r13,%r13,3), %r10   /* r10 = m*8? Wait: m*8 = m*4*2? Actually 8 bytes per double.
                                   * r10 = m * 8. Use lea: r13*8 = r13*2*4 -> simpler: imul $8, %r13, %r10
                                   * But we need original m later. Let's compute with imul.
                                   */
    imulq   $8, %r13, %r10        /* r10 = stride_A = m * 8 */
    imulq   $8, %r12, %r11        /* r11 = stride_B = n * 8 */

    /* Broadcast alpha to ymm0 */
    vbroadcastsd  %xmm0, %ymm0    /* ymm0 = [alpha, alpha, alpha, alpha] */

    /* Initialize accumulators ymm1-ymm8 to zero */
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7
    vxorpd  %ymm8, %ymm8, %ymm8

    /* Main loop: k from m-1 down to 0 */
    movq    %r13, %rax            /* rax = m (original m) */
    decq    %rax                  /* rax = m-1 = k */
    jmp     .L_loop_entry

.align 16
.L_loop_k:
    /* At top of loop, rax = k (current row index, descending) */
    /* r14 = A + k * stride_A, r15 = B + k * stride_B */
    /* Load B[k] vector by vector, process 4 columns at a time */
    xorq    %rbx, %rbx            /* rbx = column index j */
    cmpq    $4, %r12
    jb      .L_scalar_columns     /* if n < 4, go scalar */

.L_vector_columns:
    /* Vectorized inner loop: process 4 columns per iteration */
    vmovupd (%r15,%rbx,8), %ymm9      /* ymm9 = B[k][j:j+3] */
    /* For each i from k-1 down to max(0, k-8), accumulate A[k][i] * B[k][:] */
    /* We unroll up to 8 rows. Check bounds for each. */
    /* i = k-1 -> accumulator ymm1 */
    testq   %rax, %rax
    jz      .L_after_accum1           /* if k==0, no i < k */
    vbroadcastsd  (%r14), %ymm10      /* ymm10 = A[k][k-1] (since A[k] row, column k-1 is at offset (k-1)*8) */
    vfmadd231pd   %ymm9, %ymm10, %ymm1/* ymm1 += A[k][k-1] * B[k][:] */
.L_after_accum1:
    /* i = k-2 -> ymm2 */
    cmpq    $1, %rax
    jbe     .L_after_accum2
    vbroadcastsd  -8(%r14), %ymm10    /* A[k][k-2] */
    vfmadd231pd   %ymm9, %ymm10, %ymm2
.L_after_accum2:
    /* i = k-3 -> ymm3 */
    cmpq    $2, %rax
    jbe     .L_after_accum3
    vbroadcastsd  -16(%r14), %ymm10
    vfmadd231pd   %ymm9, %ymm10, %ymm3
.L_after_accum3:
    /* i = k-4 -> ymm4 */
    cmpq    $3, %rax
    jbe     .L_after_accum4
    vbroadcastsd  -24(%r14), %ymm10
    vfmadd231pd   %ymm9, %ymm10, %ymm4
.L_after_accum4:
    /* i = k-5 -> ymm5 */
    cmpq    $4, %rax
    jbe     .L_after_accum5
    vbroadcastsd  -32(%r14), %ymm10
    vfmadd231pd   %ymm9, %ymm10, %ymm5
.L_after_accum5:
    /* i = k-6 -> ymm6 */
    cmpq    $5, %rax
    jbe     .L_after_accum6
    vbroadcastsd  -40(%r14), %ymm10
    vfmadd231pd   %ymm9, %ymm10, %ymm6
.L_after_accum6:
    /* i = k-7 -> ymm7 */
    cmpq    $6, %rax
    jbe     .L_after_accum7
    vbroadcastsd  -48(%r14), %ymm10
    vfmadd231pd   %ymm9, %ymm10, %ymm7
.L_after_accum7:
    /* i = k-8 -> ymm8 */
    cmpq    $7, %rax
    jbe     .L_after_accum8
    vbroadcastsd  -56(%r14), %ymm10
    vfmadd231pd   %ymm9, %ymm10, %ymm8
.L_after_accum8:

    addq    $4, %rbx
    cmpq    %r12, %rbx
    jne     .L_vector_columns

.L_scalar_columns:
    /* Scalar remainder for columns not multiple of 4 */
    cmpq    %r12, %rbx
    jae     .L_done_columns
.L_scalar_loop:
    /* Load B[k][j] */
    movsd   (%r15,%rbx,8), %xmm9
    /* Accumulate for i = k-1 .. k-8 */
    testq   %rax, %rax
    jz      .L_scalar_accum_done1
    mulsd   (%r14), %xmm9
    vaddsd  %xmm9, %xmm1, %xmm1      /* ymm1 low += ... but ymm1 is vector. We only use low element for scalar? */
    /* Actually, for scalar columns we should use scalar registers or vector low.
     * Since we only have a few scalar columns (0-3), we can use scalar xmm registers
     * for the accumulators' low elements. But our accumulators are in ymm1-ymm8.
     * We can extract low, add, insert. Or keep separate scalar accumulators.
     * Simpler: process scalar columns with vector of 1 element (using xmm).
     * But we already have ymm1-ymm8 holding vector accumulators for 4-wide.
     * For remainder columns, we can just use the low 64 bits of ymm1-ymm8.
     * Let's do: vmovsd %xmm9, %xmm10; vmulsd (%r14), %xmm10, %xmm10; vaddsd %xmm10, %xmm1, %xmm1
     * However, vaddsd only affects low 64 bits, upper bits unchanged. That's fine.
     */
    vmovsd  %xmm9, %xmm10
    vmulsd  (%r14), %xmm10, %xmm10
    vaddsd  %xmm10, %xmm1, %xmm1
.L_scalar_accum_done1:
    cmpq    $1, %rax
    jbe     .L_scalar_accum_done2
    vmovsd  %xmm9, %xmm10
    vmulsd  -8(%r14), %xmm10, %xmm10
    vaddsd  %xmm10, %xmm2, %xmm2
.L_scalar_accum_done2:
    cmpq    $2, %rax
    jbe     .L_scalar_accum_done3
    vmovsd  %xmm9, %xmm10
    vmulsd  -16(%r14), %xmm10, %xmm10
    vaddsd  %xmm10, %xmm3, %xmm3
.L_scalar_accum_done3:
    cmpq    $3, %rax
    jbe     .L_scalar_accum_done4
    vmovsd  %xmm9, %xmm10
    vmulsd  -24(%r14), %xmm10, %xmm10
    vaddsd  %xmm10, %xmm4, %xmm4
.L_scalar_accum_done4:
    cmpq    $4, %rax
    jbe     .L_scalar_accum_done5
    vmovsd  %xmm9, %xmm10
    vmulsd  -32(%r14), %xmm10, %xmm10
    vaddsd  %xmm10, %xmm5, %xmm5
.L_scalar_accum_done5:
    cmpq    $5, %rax
    jbe     .L_scalar_accum_done6
    vmovsd  %xmm9, %xmm10
    vmulsd  -40(%r14), %xmm10, %xmm10
    vaddsd  %xmm10, %xmm6, %xmm6
.L_scalar_accum_done6:
    cmpq    $6, %rax
    jbe     .L_scalar_accum_done7
    vmovsd  %xmm9, %xmm10
    vmulsd  -48(%r14), %xmm10, %xmm10
    vaddsd  %xmm10, %xmm7, %xmm7
.L_scalar_accum_done7:
    cmpq    $7, %rax
    jbe     .L_scalar_accum_done8
    vmovsd  %xmm9, %xmm10
    vmulsd  -56(%r14), %xmm10, %xmm10
    vaddsd  %xmm10, %xmm8, %xmm8
.L_scalar_accum_done8:

    incq    %rbx
    cmpq    %r12, %rbx
    jne     .L_scalar_loop

.L_done_columns:
    /* After processing all columns for this k, check if k==0 to write back row 0 */
    testq   %rax, %rax
    jz      .L_write_row0

    /* Decrement k, update pointers */
    decq    %rax
    subq    %r10, %r14        /* A -= stride_A */
    subq    %r11, %r15        /* B -= stride_B */
    jmp     .L_loop_k

.L_loop_entry:
    /* First iteration: rax = m-1, r14 = A + (m-1)*stride_A, r15 = B + (m-1)*stride_B */
    imulq   %r10, %rax, %rdx  /* rdx = (m-1)*stride_A */
    addq    %rdx, %r14        /* r14 = A + (m-1)*stride_A */
    imulq   %r11, %rax, %rdx
    addq    %rdx, %r15        /* r15 = B + (m-1)*stride_B */
    jmp     .L_loop_k

.L_write_row0:
    /* k == 0. The accumulators ymm1..ymm8 hold sums for rows i = -1? No.
     * When k=1, we accumulated into ymm1 (i=0). Then k becomes 0, we exit loop.
     * So after loop, ymm1 holds sum for row 0, ymm2 for row -1 (invalid), etc.
     * We only need to write row 0.
     * But wait: our loop runs for k from m-1 down to 0 inclusive? At k=0, we did not accumulate (since no i<0).
     * Then we jump to .L_write_row0 directly after processing columns for k=0.
     * At that point, the accumulators hold sums for rows i = 0..7? Let's trace:
     * For k = m-1: accumulators updated for i = m-2 .. m-9 (ymm1..ymm8)
     * For k = m-2: accumulators updated for i = m-3 .. m-10, but ymm1 now holds sum for i=m-2? No.
     * Actually, we used fixed mapping: ymm1 always for i=k-1, ymm2 for i=k-2, etc.
     * When k decrements, the row index for ymm1 changes.
     * This sliding window approach only works if we write out the row when it leaves the window.
     * Row i leaves the window when k = i (since then i = k-1? No, when k = i+1, row i is in ymm1.
     * When k becomes i, row i is no longer in any accumulator (since i < k false).
     * So we should write row i when k == i.
     * In our loop, at the start of iteration k, the accumulators hold sums for rows i = k-1, k-2, ..., k-8.
     * We need to write row k-1 before updating accumulators for this k? Or after?
     * The formula: B[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
     * The sum is over k > i. When we are at iteration k, we are adding the term for this k to all i < k.
     * So after processing iteration k, the accumulators for i < k have the sum including k.
     * When we move to k-1, the accumulator for i = k-1 now has the complete sum (since all k' > k-1 have been processed).
     * Therefore, at the start of iteration k (with k from m-1 down to 1), the accumulator for i = k-1 (ymm1) is complete.
     * We should write row i = k-1 at the start of iteration k (or end of previous iteration).
     * Let's restructure: At top of loop for k, write row k-1 (if k>0) using ymm1, then shift accumulators down,
     * then process current k to add to new ymm1..ymm8.
     * This is a classic sliding window.
     * Current code does not do this; it only writes row 0 at the end.
     * We need to fix the algorithm.
     */

    /* SCRATCH: The above implementation is flawed. Let's redesign properly. */

    /* We'll restart with a correct sliding window approach. */

    /* Due to complexity, I'll write a simpler but correct version:
     * For each row i from m-1 down to 0:
     *   Load B[i] into vector registers (or keep in memory)
     *   For each k from i+1 to m-1: but that's forward.
     * Better: iterate i from m-1 down to 0, maintain accumulators for rows > i? No.
     * The standard BLAS-like trmm for lower triangular is:
     * for i = 0 to m-1:
     *   for j = 0 to n-1:
     *       tmp = B[i][j]
     *       for k = i+1 to m-1:
     *           tmp += A[k][i] * B[k][j]
     *       B[i][j] = alpha * tmp
     * This requires B[k][j] for k > i, which are already updated? No, B is input and output.
     * The spec says: B[i][j] <- alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
     * Note: B[k][j] on RHS is the *original* B[k][j] or updated? It says "B is input and output: it is overwritten with the result."
     * Usually in trmm, the operation is B := alpha * A * B (or similar). Here A is unit lower triangular.
     * The formula given: for each row i in increasing order: B[i][j] <- alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
     * Since i increases, when computing row i, rows k > i have *not* been updated yet (they will be updated later).
     * So B[k][j] on RHS is the original input B[k][j]. This is a matrix multiplication: B_new = alpha * (I + L) * B_old, where L is strictly lower part of A.
     * So we can read all B[k] from original input. But B is overwritten in place. So we must read B[k] before overwriting.
     * Since we process i increasing, we overwrite B[i] after reading all B[k>i]. So we can just read B[k] from memory as long as we haven't overwritten it yet.
     * But we overwrite B[i] after using it for earlier rows? No, row i is only used as RHS for rows < i. Since we go increasing i, row i is used as RHS for rows 0..i-1 which are already done. So we can overwrite B[i] immediately after computing it.
     * Therefore, the algorithm is:
     *   for i = 0 to m-1:
     *       load B[i] (original) into registers
     *       compute sum over k=i+1..m-1 of A[k][i] * B[k] (original B[k])
     *       B[i] = alpha * (B[i] + sum)
     *       store B[i]
     * This requires accessing A[k][i] for k>i (column i of A) and B[k] (rows k>i).
     * This is column access of A (bad for row-major) and row access of B (good).
     * We can transpose A mentally? Or we can iterate k outer loop as before but correctly.
     * Let's stick with k outer loop descending, but write rows when they become complete.
     * At iteration k (descending from m-1 to 0), we add contribution of row k to all rows i < k.
     * Row i becomes complete after iteration i+1 is processed.
     * So at start of iteration k, row k-1 is complete (if k>0). We should write row k-1.
     * We need to keep accumulators for rows k-1, k-2, ..., k-8.
     * When we move from k to k-1:
     *   - Write row k-1 (held in acc1)
     *   - Shift: acc2 -> acc1, acc3 -> acc2, ..., acc8 -> acc7
     *   - Clear acc8 (for new row k-8)
     *   - Then add contributions of row k-1 to acc1..acc8 (which now correspond to rows k-2..k-9)
     * This is correct.
     * Let's implement this sliding window.
     */

    /* Given the time, I will provide a correct, optimized implementation using this sliding window.
     * The previous code block was incomplete/incorrect. I'll write the full correct version now. */

    /* Epilogue for the previous attempt (just to exit) */
    jmp .L_epilogue

/* We need to rewrite the whole function. Let's do it cleanly. */
