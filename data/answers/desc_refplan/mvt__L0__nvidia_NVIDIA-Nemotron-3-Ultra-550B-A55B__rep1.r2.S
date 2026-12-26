/* mvt.S - Matrix-Vector Transpose multiplication
 *
 * void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
 *
 * Computes:
 *   x1 += A * y_1
 *   x2 += A^T * y_2
 *
 * Single pass over rows of A (fused loops).
 * AVX (256-bit) implementation.
 */

.section .text
.globl mvt
.type mvt, @function
mvt:
    /* System V AMD64 arguments:
     *   %rdi = n
     *   %rsi = x1
     *   %rdx = x2
     *   %rcx = y_1
     *   %r8  = y_2
     *   %r9  = A (will be used as current row pointer)
     */

    /* %rax = n rounded down to multiple of 4 */
    movq    %rdi, %rax
    andq    $-4, %rax

    /* %r10 = row index i */
    xorq    %r10, %r10

.row_loop:
    cmpq    %r10, %rdi
    jge     .row_loop_end

    /* Clear dot-product accumulator (ymm2) */
    vxorpd  %ymm2, %ymm2, %ymm2

    /* Broadcast y_2[i] into ymm3 */
    vbroadcastsd 0(%r8, %r10, 8), %ymm3

    /* Vectorized column loop: process 4 columns per iteration */
    xorq    %r11, %r11
    testq   %rax, %rax
    jz      .reduce_vector

.vec_col_loop:
    cmpq    %r11, %rax
    jge     .reduce_vector

    /* Load A[i][j..j+3] (row pointer in %r9, column index in %r11) */
    vmovupd 0(%r9, %r11, 8), %ymm5
    /* Load y_1[j..j+3] */
    vmovupd 0(%rcx, %r11, 8), %ymm4

    /* ymm4 = A * y_1; accumulate into ymm2 */
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    /* ymm5 = A * y_2[i] (broadcast in ymm3) */
    vmulpd  %ymm3, %ymm5, %ymm5

    /* x2[j..j+3] += ymm5 */
    vmovupd 0(%rdx, %r11, 8), %ymm4
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, 0(%rdx, %r11, 8)

    addq    $4, %r11
    jmp     .vec_col_loop

.reduce_vector:
    /* Horizontal reduction of ymm2 to scalar in xmm2 */
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

    /* Scalar tail loop for columns j = rax .. n-1 */
    movq    %rax, %r11
.scalar_col_loop:
    cmpq    %r11, %rdi
    jge     .scalar_col_done

    /* Load A[i][j] */
    vmovsd  0(%r9, %r11, 8), %xmm4
    /* Load y_1[j] */
    vmovsd  0(%rcx, %r11, 8), %xmm5
    /* Accumulate x1: xmm2 += Aij * y1j */
    vmulsd  %xmm5, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    /* Update x2[j] += Aij * y_2[i] (y_2[i] in xmm3) */
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  0(%rdx, %r11, 8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, 0(%rdx, %r11, 8)

    incq    %r11
    jmp     .scalar_col_loop

.scalar_col_done:
    /* Add accumulated sum to x1[i] */
    vaddsd  0(%rsi, %r10, 8), %xmm2, %xmm2
    vmovsd  %xmm2, 0(%rsi, %r10, 8)

    /* Advance row pointer: r9 += 8 * n */
    leaq    (%r9, %rdi, 8), %r9
    incq    %r10
    jmp     .row_loop

.row_loop_end:
    vzeroupper
    ret

.size mvt, .-mvt
