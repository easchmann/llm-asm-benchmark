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
 * Implementation:
 * - Iterate k from m-1 down to 0. Maintain 8 vector accumulators (ymm1-ymm8)
 *   for rows i = k-1, k-2, ..., k-8 (sliding window).
 * - At start of iteration k (k>0), accumulator ymm1 holds the complete sum for
 *   row i = k-1. We finalize it (add B[k-1], multiply by alpha) and store it.
 * - Then shift accumulators down (ymm2->ymm1, ..., ymm8->ymm7, clear ymm8).
 * - Then process current row k: load B[k] in chunks of 4 columns, and for each
 *   i < k (up to 8) add A[k][i] * B[k][:] to the corresponding accumulator
 *   using FMA (vfmadd231pd).
 * - After loop finishes (k=0 processed), the window holds rows -1..-8 (invalid).
 *   Row 0 was written at start of iteration k=1.
 * - Uses AVX2 (256-bit, 4 doubles). Scalar cleanup for n % 4 != 0.
 * - No function calls, System V AMD64 ABI.
 */

.section .text
.global trmm
.type trmm, @function
.align 32

trmm:
    /* Prologue: save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments:
     *  rdi = m (rows)
     *  rsi = n (cols)
     *  xmm0 = alpha (double)
     *  rcx = A (const double*)
     *  r8  = B (double*)
     */

    movq    %rdi, %r13            /* r13 = m */
    movq    %rsi, %r12            /* r12 = n */
    movq    %rcx, %r14            /* r14 = A base */
    movq    %r8,  %r15            /* r15 = B base */
    movq    %r8,  %r9             /* r9 = B base (for stores) */

    /* Strides in bytes */
    imulq   $8, %r13, %r10        /* r10 = stride_A = m * 8 */
    imulq   $8, %r12, %r11        /* r11 = stride_B = n * 8 */

    /* Broadcast alpha to ymm0 */
    vbroadcastsd  %xmm0, %ymm0    /* ymm0 = [alpha, alpha, alpha, alpha] */

    /* Initialize 8 accumulators to zero (ymm1..ymm8) */
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7
    vxorpd  %ymm8, %ymm8, %ymm8

    /* Pointers to current row k: start at k = m-1 */
    movq    %r13, %rax            /* rax = m */
    decq    %rax                  /* rax = k = m-1 */
    imulq   %r10, %rax, %rdx      /* rdx = k * stride_A */
    addq    %rdx, %r14            /* r14 = A + k*stride_A = A[k] */
    imulq   %r11, %rax, %rdx      /* rdx = k * stride_B */
    addq    %rdx, %r15            /* r15 = B + k*stride_B = B[k] */

    /* Main loop: k from m-1 down to 0 */
    .align 16
.L_loop_k:
    /* At top of loop: rax = k, r14 = A[k], r15 = B[k] */
    /* Accumulators ymm1..ymm8 correspond to rows i = k-1, k-2, ..., k-8 */

    /* If k > 0, row i = k-1 is complete in ymm1. Finalize and store it. */
    testq   %rax, %rax
    jz      .L_k_is_zero          /* if k==0, skip write (row -1 invalid) */

    /* Write row i = k-1 */
    leaq    -1(%rax), %rbx        /* rbx = i = k-1 */
    imulq   %r11, %rbx, %rdx      /* rdx = i * stride_B */
    addq    %r9, %rdx             /* rdx = B[i] (destination) */
    movq    %rdx, %rbp            /* rbp = B[i] pointer (save for scalar) */

    /* Vectorized store for multiples of 4 columns */
    xorq    %rdx, %rdx            /* rdx = column index j */
    cmpq    $4, %r12
    jb      .L_write_row_scalar

.L_write_row_vector:
    /* Load original B[i][j:j+3] */
    vmovupd (%rbp,%rdx,8), %ymm9
    /* Add accumulated sum (ymm1) */
    vaddpd  %ymm1, %ymm9, %ymm9
    /* Multiply by alpha */
    vmulpd  %ymm0, %ymm9, %ymm9
    /* Store */
    vmovupd %ymm9, (%rbp,%rdx,8)

    addq    $4, %rdx
    cmpq    %r12, %rdx
    jne     .L_write_row_vector

.L_write_row_scalar:
    cmpq    %r12, %rdx
    jae     .L_write_row_done
.L_write_row_scalar_loop:
    /* Scalar: load B[i][j], add ymm1 low, mul alpha, store */
    vmovsd  (%rbp,%rdx,8), %xmm9
    vaddsd  %xmm1, %xmm9, %xmm9
    vmulsd  %xmm0, %xmm9, %xmm9
    vmovsd  %xmm9, (%rbp,%rdx,8)
    incq    %rdx
    cmpq    %r12, %rdx
    jne     .L_write_row_scalar_loop
.L_write_row_done:

    /* Shift accumulators down: ymm2->ymm1, ymm3->ymm2, ..., ymm8->ymm7, clear ymm8 */
    vmovapd %ymm2, %ymm1
    vmovapd %ymm3, %ymm2
    vmovapd %ymm4, %ymm3
    vmovapd %ymm5, %ymm4
    vmovapd %ymm6, %ymm5
    vmovapd %ymm7, %ymm6
    vmovapd %ymm8, %ymm7
    vxorpd  %ymm8, %ymm8, %ymm8   /* clear ymm8 for new row k-8 */

.L_k_is_zero:
    /* Now process current row k: add contributions to accumulators for i < k */
    /* Load B[k] in chunks of 4 columns */
    xorq    %rbx, %rbx            /* rbx = column index j */
    cmpq    $4, %r12
    jb      .L_process_scalar_cols

.L_process_vector_cols:
    /* Load 4 elements of B[k] */
    vmovupd (%r15,%rbx,8), %ymm9  /* ymm9 = B[k][j:j+3] */

    /* Accumulate into ymm1..ymm8 for i = k-1 .. k-8 (if valid) */
    /* i = k-1 -> ymm1, uses A[k][k-1] at offset (k-1)*8 from A[k] = -8(%r14) */
    testq   %rax, %rax
    jz      .L_after_acc1
    vbroadcastsd  -8(%r14), %ymm10
    vfmadd231pd   %ymm9, %ymm10, %ymm1
.L_after_acc1:
    /* i = k-2 -> ymm2, A[k][k-2] at -16(%r14) */
    cmpq    $1, %rax
    jbe     .L_after_acc2
    vbroadcastsd  -16(%r14), %ymm10
    vfmadd231pd   %ymm9, %ymm10, %ymm2
.L_after_acc2:
    /* i = k-3 -> ymm3 */
    cmpq    $2, %rax
    jbe     .L_after_acc3
    vbroadcastsd  -24(%r14), %ymm10
    vfmadd231pd   %ymm9, %ymm10, %ymm3
.L_after_acc3:
    /* i = k-4 -> ymm4 */
    cmpq    $3, %rax
    jbe     .L_after_acc4
    vbroadcastsd  -32(%r14), %ymm10
    vfmadd231pd   %ymm9, %ymm10, %ymm4
.L_after_acc4:
    /* i = k-5 -> ymm5 */
    cmpq    $4, %rax
    jbe     .L_after_acc5
    vbroadcastsd  -40(%r14), %ymm10
    vfmadd231pd   %ymm9, %ymm10, %ymm5
.L_after_acc5:
    /* i = k-6 -> ymm6 */
    cmpq    $5, %rax
    jbe     .L_after_acc6
    vbroadcastsd  -48(%r14), %ymm10
    vfmadd231pd   %ymm9, %ymm10, %ymm6
.L_after_acc6:
    /* i = k-7 -> ymm7 */
    cmpq    $6, %rax
    jbe     .L_after_acc7
    vbroadcastsd  -56(%r14), %ymm10
    vfmadd231pd   %ymm9, %ymm10, %ymm7
.L_after_acc7:
    /* i = k-8 -> ymm8 */
    cmpq    $7, %rax
    jbe     .L_after_acc8
    vbroadcastsd  -64(%r14), %ymm10
    vfmadd231pd   %ymm9, %ymm10, %ymm8
.L_after_acc8:

    addq    $4, %rbx
    cmpq    %r12, %rbx
    jne     .L_process_vector_cols

.L_process_scalar_cols:
    cmpq    %r12, %rbx
    jae     .L_done_processing_cols
.L_process_scalar_loop:
    /* Load B[k][j] scalar */
    vmovsd  (%r15,%rbx,8), %xmm9

    testq   %rax, %rax
    jz      .L_sacc1_done
    vmovsd  %xmm9, %xmm10
    vmulsd  -8(%r14), %xmm10, %xmm10
    vaddsd  %xmm10, %xmm1, %xmm1
.L_sacc1_done:
    cmpq    $1, %rax
    jbe     .L_sacc2_done
    vmovsd  %xmm9, %xmm10
    vmulsd  -16(%r14), %xmm10, %xmm10
    vaddsd  %xmm10, %xmm2, %xmm2
.L_sacc2_done:
    cmpq    $2, %rax
    jbe     .L_sacc3_done
    vmovsd  %xmm9, %xmm10
    vmulsd  -24(%r14), %xmm10, %xmm10
    vaddsd  %xmm10, %xmm3, %xmm3
.L_sacc3_done:
    cmpq    $3, %rax
    jbe     .L_sacc4_done
    vmovsd  %xmm9, %xmm10
    vmulsd  -32(%r14), %xmm10, %xmm10
    vaddsd  %xmm10, %xmm4, %xmm4
.L_sacc4_done:
    cmpq    $4, %rax
    jbe     .L_sacc5_done
    vmovsd  %xmm9, %xmm10
    vmulsd  -40(%r14), %xmm10, %xmm10
    vaddsd  %xmm10, %xmm5, %xmm5
.L_sacc5_done:
    cmpq    $5, %rax
    jbe     .L_sacc6_done
    vmovsd  %xmm9, %xmm10
    vmulsd  -48(%r14), %xmm10, %xmm10
    vaddsd  %xmm10, %xmm6, %xmm6
.L_sacc6_done:
    cmpq    $6, %rax
    jbe     .L_sacc7_done
    vmovsd  %xmm9, %xmm10
    vmulsd  -56(%r14), %xmm10, %xmm10
    vaddsd  %xmm10, %xmm7, %xmm7
.L_sacc7_done:
    cmpq    $7, %rax
    jbe     .L_sacc8_done
    vmovsd  %xmm9, %xmm10
    vmulsd  -64(%r14), %xmm10, %xmm10
    vaddsd  %xmm10, %xmm8, %xmm8
.L_sacc8_done:

    incq    %rbx
    cmpq    %r12, %rbx
    jne     .L_process_scalar_loop

.L_done_processing_cols:
    /* Move to previous row k-1 */
    testq   %rax, %rax
    jz      .L_loop_exit          /* if k==0, we are done */
    decq    %rax                  /* k-- */
    subq    %r10, %r14            /* A[k-1] = A[k] - stride_A */
    subq    %r11, %r15            /* B[k-1] = B[k] - stride_B */
    jmp     .L_loop_k

.L_loop_exit:
    /* All rows written. Restore registers and return. */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size trmm, .-trmm
