/*
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 *   x1 += A  * y_1
 *   x2 += A^T* y_2      (A is n x n, row-major)
 *
 * System V AMD64:  rdi = n, rsi = x1, rdx = x2,
 *                  rcx = y_1, r8 = y_2, r9 = A
 *
 * Register allocation:
 *   rax = n4 = n & -4        (vector-loop bound)
 *   rbx = &A[i][0]           (row pointer, callee-saved)
 *   r10 = i                  (row index)
 *   r11 = j                  (column index)
 *   ymm0/xmm0 = dot-product accumulator for x1[i]
 *   ymm1/xmm1 = broadcast y_2[i]
 *   ymm2/ymm3 = scratch
 */
    .text
    .globl  mvt
    .type   mvt, @function
mvt:
    pushq   %rbx                    /* preserve callee-saved rbx */
    movq    %rdi, %rax
    andq    $-4, %rax               /* rax = n rounded down to multiple of 4 */
    movq    %r9, %rbx               /* rbx = &A[0][0] */
    xorl    %r10d, %r10d            /* i = 0 */

.Lrow:
    vbroadcastsd (%r8,%r10,8), %ymm1   /* ymm1 = { y_2[i], y_2[i], y_2[i], y_2[i] } */
    vxorpd  %ymm0, %ymm0, %ymm0        /* row dot-product accumulator = 0 */
    xorl    %r11d, %r11d               /* j = 0 */
    cmpq    %rax, %r11
    jae     .Lreduce                   /* skip vector part when n4 = 0 */

    /* vectorized columns: 4 doubles per iteration while j < n4 */
.Lvec:
    vmovupd (%rbx,%r11,8), %ymm2       /* A[i][j..j+3] */
    vmovupd (%rcx,%r11,8), %ymm3       /* y_1[j..j+3] */
    vmulpd  %ymm3, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0        /* acc += A[i][j..j+3] * y_1[j..j+3] */
    vmulpd  %ymm1, %ymm2, %ymm2        /* A[i][j..j+3] * y_2[i] */
    vaddpd  (%rdx,%r11,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%r11,8)       /* x2[j..j+3] += ... */
    addq    $4, %r11
    cmpq    %rax, %r11
    jb      .Lvec

    /* fold 4 lanes of ymm0 into scalar xmm0 */
.Lreduce:                                /* r11 == n4 here */
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0          /* lane0+lane2, lane1+lane3 */
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0          /* final scalar partial sum */

    /* scalar remainder: columns n4 .. n-1 (0..3 iterations) */
    cmpq    %rdi, %r11
    jae     .Lstorex1
.Lrem:
    vmovsd  (%rbx,%r11,8), %xmm2         /* A[i][j] */
    vmulsd  (%rcx,%r11,8), %xmm2, %xmm3  /* A[i][j] * y_1[j] */
    vaddsd  %xmm3, %xmm0, %xmm0
    vmulsd  %xmm1, %xmm2, %xmm2          /* A[i][j] * y_2[i] */
    vaddsd  (%rdx,%r11,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%r11,8)         /* x2[j] += ... */
    incq    %r11
    cmpq    %rdi, %r11
    jb      .Lrem

    /* finish row: x1[i] += dot(A[i][:], y_1) */
.Lstorex1:
    vaddsd  (%rsi,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)

    leaq    (%rbx,%rdi,8), %rbx          /* advance to next row: rbx += 8*n */
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow

    vzeroupper
    popq    %rbx
    ret
    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
