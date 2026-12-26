/*
 * mvt: Matrix-Vector Transpose multiply-add
 * 
 * void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
 * 
 * Computes:
 *   x1 += A * y_1
 *   x2 += A^T * y_2
 * 
 * A is n x n row-major matrix
 * All arrays have n elements, n >= 1
 * No arrays overlap
 */
.section .text
.global mvt
.type mvt, @function
.align 32

mvt:
    /* Save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Parameters:
     *   %rdi = n
     *   %rsi = x1
     *   %rdx = x2
     *   %rcx = y_1
     *   %r8  = y_2
     *   %r9  = A
     */

    movq    %rdi, %rbp        /* n */
    movq    %rsi, %r12        /* x1 */
    movq    %rdx, %r13        /* x2 */
    movq    %rcx, %r14        /* y_1 */
    movq    %r8,  %r15        /* y_2 */
    movq    %r9,  %rbx        /* A */

    testq   %rbp, %rbp
    jle     .Ldone            /* n <= 0, nothing to do */

    /* Initialize x1 and x2 accumulators to zero for vectorized part */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    /* Vectorized loop: process 4 rows at a time */
    movq    $0, %rax          /* row index i */
    movq    %rbp, %rcx
    shrq    $2, %rcx          /* n / 4 */
    je      .Lscalar_rows

.Lvec_rows:
    /* Load 4 elements of x1 and x2 for rows i, i+1, i+2, i+3 */
    vmovupd (%r12, %rax, 8), %ymm4
    vmovupd (%r13, %rax, 8), %ymm5

    /* Initialize accumulators for dot products */
    vxorpd  %ymm6, %ymm6, %ymm6   /* sum for x1[i..i+3] */
    vxorpd  %ymm7, %ymm7, %ymm7   /* sum for x2[i..i+3] */

    /* Inner loop over columns */
    movq    $0, %rdx          /* column index j */
    
.Lvec_cols:
    /* Load 4 elements of y_1 and y_2 */
    vmovupd (%r14, %rdx, 8), %ymm8    /* y_1[j..j+3] */
    vmovupd (%r15, %rdx, 8), %ymm9    /* y_2[j..j+3] */

    /* Process 4 rows for this column block */
    /* Row i */
    vmovupd (%rbx, %rax, 8), %ymm10   /* A[i, j..j+3] */
    vmulpd  %ymm8, %ymm10, %ymm11
    vaddpd  %ymm11, %ymm6, %ymm6      /* accumulate for x1[i] */
    
    vmovupd (%rbx, %rax, 8), %ymm10   /* A[i, j..j+3] */
    vmulpd  %ymm9, %ymm10, %ymm11
    vaddpd  %ymm11, %ymm7, %ymm7      /* accumulate for x2[i] */

    /* Row i+1 */
    leaq    8(%rbx, %rax, 8), %r10    /* A + (i+1)*n*8 + j*8 */
    vmovupd (%r10, %rdx, 8), %ymm10
    vmulpd  %ymm8, %ymm10, %ymm11
    vaddpd  %ymm11, %ymm6, %ymm6
    
    vmovupd (%r10, %rdx, 8), %ymm10
    vmulpd  %ymm9, %ymm10, %ymm11
    vaddpd  %ymm11, %ymm7, %ymm7

    /* Row i+2 */
    leaq    16(%rbx, %rax, 8), %r10   /* A + (i+2)*n*8 + j*8 */
    vmovupd (%r10, %rdx, 8), %ymm10
    vmulpd  %ymm8, %ymm10, %ymm11
    vaddpd  %ymm11, %ymm6, %ymm6
    
    vmovupd (%r10, %rdx, 8), %ymm10
    vmulpd  %ymm9, %ymm10, %ymm11
    vaddpd  %ymm11, %ymm7, %ymm7

    /* Row i+3 */
    leaq    24(%rbx, %rax, 8), %r10   /* A + (i+3)*n*8 + j*8 */
    vmovupd (%r10, %rdx, 8), %ymm10
    vmulpd  %ymm8, %ymm10, %ymm11
    vaddpd  %ymm11, %ymm6, %ymm6
    
    vmovupd (%r10, %rdx, 8), %ymm10
    vmulpd  %ymm9, %ymm10, %ymm11
    vaddpd  %ymm11, %ymm7, %ymm7

    addq    $4, %rdx
    cmpq    %rbp, %rdx
    jl      .Lvec_cols

    /* Horizontal sum of accumulators for the 4 rows */
    /* Sum ymm6 (4 x1 values) */
    vhaddpd %ymm6, %ymm6, %ymm6
    vhaddpd %ymm6, %ymm6, %ymm6
    vperm2f128 $0x1, %ymm6, %ymm6, %ymm10
    vaddpd  %ymm10, %ymm6, %ymm6
    vhaddpd %ymm6, %ymm6, %ymm6

    /* Sum ymm7 (4 x2 values) */
    vhaddpd %ymm7, %ymm7, %ymm7
    vhaddpd %ymm7, %ymm7, %ymm7
    vperm2f128 $0x1, %ymm7, %ymm7, %ymm10
    vaddpd  %ymm10, %ymm7, %ymm7
    vhaddpd %ymm7, %ymm7, %ymm7

    /* Add to x1 and x2 */
    vaddpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm7, %ymm7
    vmovupd %ymm6, (%r12, %rax, 8)
    vmovupd %ymm7, (%r13, %rax, 8)

    addq    $4, %rax
    decq    %rcx
    jne     .Lvec_rows

.Lscalar_rows:
    /* Handle remaining rows (0-3) */
    cmpq    %rbp, %rax
    jge     .Ldone

.Lscalar_loop:
    /* Compute dot product for row rax: x1[i] += sum_j A[i,j] * y_1[j] */
    /*                         x2[i] += sum_j A[j,i] * y_2[j] */
    vxorpd  %xmm4, %xmm4, %xmm4
    vxorpd  %xmm5, %xmm5, %xmm5
    movq    $0, %rdx

.Lscalar_cols:
    /* x1: A[i,j] * y_1[j] */
    vmovsd  (%rbx, %rax, 8), %xmm6
    vmulsd  (%r14, %rdx, 8), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm4, %xmm4

    /* x2: A[j,i] * y_2[j] */
    vmovsd  (%rbx, %rdx, 8), %xmm6
    vmulsd  (%r15, %rdx, 8), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5

    addq    $1, %rdx
    cmpq    %rbp, %rdx
    jl      .Lscalar_cols

    /* Add to x1 and x2 */
    vaddsd  (%r12, %rax, 8), %xmm4, %xmm4
    vaddsd  (%r13, %rax, 8), %xmm5, %xmm5
    vmovsd  %xmm4, (%r12, %rax, 8)
    vmovsd  %xmm5, (%r13, %rax, 8)

    addq    $1, %rax
    cmpq    %rbp, %rax
    jl      .Lscalar_loop

.Ldone:
    /* Restore registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mvt, .-mvt
