/*
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A);
 *
 *   x1 += A   * y_1
 *   x2 += A^T * y_2
 *
 * A is row-major, n x n, element (i,j) is A[i*n + j].
 *
 * System V AMD64 ABI:
 *   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 *
 * Uses AVX/AVX2 (256-bit) plus the base x86-64 ISA.  No calls.
 *
 * NOTE: scalar tails accumulate into %xmm8, never into the lane-0 part of
 * %ymm0..%ymm3.  A VEX-encoded write to %xmmN zeroes %ymmN[255:128], which
 * would corrupt two of the four partial sums kept in each accumulator.
 */

        .text
        .globl  mvt
        .type   mvt, @function
        .p2align 4
mvt:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* rbx = 8*n : row stride of A in bytes */
        movq    %rdi, %rbx
        salq    $3, %rbx

        /* =====================================================
         * Part 1 :  x1[i] += sum_j A[i*n+j] * y_1[j]   (rows of A)
         *
         *   %rdi  = n (preserved for part 2)
         *   %rsi  = x1 pointer, advanced one element per row
         *   %rdx  = x2 pointer   (untouched, used in part 2)
         *   %rcx  = y_1 base
         *   %r12  = A row pointer
         *   %r13  = end pointer of the current row
         *   %r14  = y_1 pointer for the current row
         *   %r15  = rows remaining
         * ===================================================== */
        movq    %r9, %r12              /* r12 = A row pointer          */
        movq    %rdi, %r15             /* r15 = rows remaining         */

.L1_row:
        leaq    (%r12,%rbx), %r13      /* r13 = end of current row     */
        movq    %rcx, %r14             /* r14 = y_1 (reset per row)    */

        vxorpd  %ymm0, %ymm0, %ymm0    /* 4 accumulators (4 doubles)   */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm8, %ymm8, %ymm8    /* scalar-tail accumulator      */

        /* main loop: 16 elements per iteration */
.L1_vec16:
        leaq    128(%r12), %rax
        cmpq    %r13, %rax
        ja      .L1_vec4

        vmovupd (%r12), %ymm4
        vmulpd  (%r14), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        vmovupd 32(%r12), %ymm5
        vmulpd  32(%r14), %ymm5, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1

        vmovupd 64(%r12), %ymm6
        vmulpd  64(%r14), %ymm6, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2

        vmovupd 96(%r12), %ymm7
        vmulpd  96(%r14), %ymm7, %ymm7
        vaddpd  %ymm7, %ymm3, %ymm3

        addq    $128, %r12
        addq    $128, %r14
        jmp     .L1_vec16

        /* remainder: 4 elements per iteration */
.L1_vec4:
        leaq    32(%r12), %rax
        cmpq    %r13, %rax
        ja      .L1_vec1

        vmovupd (%r12), %ymm4
        vmulpd  (%r14), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        addq    $32, %r12
        addq    $32, %r14
        jmp     .L1_vec4

        /* remainder: scalar */
.L1_vec1:
        cmpq    %r13, %r12
        jae     .L1_red

        vmovsd  (%r12), %xmm4
        vmulsd  (%r14), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm8, %xmm8    /* keep %ymm0..%ymm3 intact     */

        addq    $8, %r12
        addq    $8, %r14
        jmp     .L1_vec1

        /* horizontal reduction of ymm0..ymm3 (+ scalar tail), into x1[i] */
.L1_red:
        vextractf128 $1, %ymm0, %xmm4
        vaddpd   %xmm4, %xmm0, %xmm0
        vextractf128 $1, %ymm1, %xmm5
        vaddpd   %xmm5, %xmm1, %xmm1
        vextractf128 $1, %ymm2, %xmm6
        vaddpd   %xmm6, %xmm2, %xmm2
        vextractf128 $1, %ymm3, %xmm7
        vaddpd   %xmm7, %xmm3, %xmm3

        vaddpd   %xmm1, %xmm0, %xmm0
        vaddpd   %xmm3, %xmm2, %xmm2
        vaddpd   %xmm2, %xmm0, %xmm0

        vunpckhpd %xmm0, %xmm0, %xmm4
        vaddsd   %xmm4, %xmm0, %xmm0

        vaddsd   %xmm8, %xmm0, %xmm0   /* scalar-tail contribution     */

        vaddsd   (%rsi), %xmm0, %xmm0  /* x1[i] += sum */
        vmovsd   %xmm0, (%rsi)
        addq     $8, %rsi

        /* r12 already points at the start of the next row */
        decq     %r15
        jnz      .L1_row

        /* =====================================================
         * Part 2 :  x2[j] += sum_i y_2[i] * A[i*n+j]
         *
         *   %rdx  = x2 BASE pointer (must stay fixed!)
         *   %rsi  = x2 pointer for the current row (reset each row)
         *   %r12  = A row pointer
         *   %r13  = end pointer of the current row
         *   %r14  = y_2 pointer
         *   %r15  = rows remaining
         * ===================================================== */
        movq    %rdi, %r15             /* fresh row counter            */
        movq    %r9, %r12              /* A row pointer = A            */
        movq    %r8, %r14              /* r14 = y_2 pointer            */

.L2_row:
        leaq    (%r12,%rbx), %r13      /* r13 = end of current row     */
        movq    %rdx, %rsi             /* rsi = x2 (reset per row!)    */
        vbroadcastsd (%r14), %ymm0     /* ymm0 = y_2[i] (x4)           */

        /* main loop: 16 elements per iteration */
.L2_vec16:
        leaq    128(%r12), %rax
        cmpq    %r13, %rax
        ja      .L2_vec4

        vmovupd (%rsi), %ymm4
        vmulpd  (%r12), %ymm0, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, (%rsi)

        vmovupd 32(%rsi), %ymm4
        vmulpd  32(%r12), %ymm0, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, 32(%rsi)

        vmovupd 64(%rsi), %ymm4
        vmulpd  64(%r12), %ymm0, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, 64(%rsi)

        vmovupd 96(%rsi), %ymm4
        vmulpd  96(%r12), %ymm0, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, 96(%rsi)

        addq    $128, %r12
        addq    $128, %rsi
        jmp     .L2_vec16

        /* remainder: 4 elements per iteration */
.L2_vec4:
        leaq    32(%r12), %rax
        cmpq    %r13, %rax
        ja      .L2_vec1

        vmovupd (%rsi), %ymm4
        vmulpd  (%r12), %ymm0, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, (%rsi)

        addq    $32, %r12
        addq    $32, %rsi
        jmp     .L2_vec4

        /* remainder: scalar (no accumulator in use, so xmm writes are safe) */
.L2_vec1:
        cmpq    %r13, %r12
        jae     .L2_next

        vmovsd  (%rsi), %xmm4
        vmulsd  (%r12), %xmm0, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%rsi)

        addq    $8, %r12
        addq    $8, %rsi
        jmp     .L2_vec1

.L2_next:
        addq    $8, %r14               /* next element of y_2          */
        decq    %r15
        jnz     .L2_row

        vzeroupper

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
