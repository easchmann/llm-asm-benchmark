/* -----------------------------------------------------------------
 * gemm -  C = beta * C  +  alpha * A * B
 *
 *   void gemm(long ni, long nj, long nk,
 *             double alpha, double beta,
 *             double *C, const double *A, const double *B);
 *
 * Row major layout (all stored contiguously):
 *     A : ni x nk     element (i,k) -> A[i*nk + k]
 *     B : nk x nj     element (k,j) -> B[k*nj + j]
 *     C : ni x nj     element (i,j) -> C[i*nj + j]
 *
 * System V AMD64 argument registers:
 *     %rdi = ni     %rsi = nj     %rdx = nk
 *     %xmm0 = alpha %xmm1 = beta
 *     %rcx  = C     %r8   = A     %r9   = B
 *
 * Per output row i:
 *     C[i][j] *= beta                       (vectorised)
 *     for k: C[i][j] += (alpha*A[i][k]) * B[k][j]
 * The innermost products are accumulated in registers over blocks of
 * 8 (or 4) columns, so each element of C is read and written only once
 * and each element of B is touched only once per row i.
 * ni, nj, nk are at least 1 (per the specification).
 * ----------------------------------------------------------------- */

        .text
        .globl  gemm
        .type   gemm, @function

        .p2align 4
gemm:
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $8, %rsp              /* keep %rsp 16 byte aligned */

        vbroadcastsd %xmm0, %ymm12    /* ymm12 = [alpha x 4]          */
        vbroadcastsd %xmm1, %ymm13    /* ymm13 = [beta  x 4]          */
        leaq    0(,%rsi,8), %r10      /* r10 = 8*nj = B/C row stride  */

        testq   %rdi, %rdi
        je      .Ldone

        .p2align 4
.Lrow:                                /* for (i = 0; i < ni; ++i)     */
        movq    %rcx, %r12            /* r12 = &C[i][j]  (walks with j)*/
        movq    %r9,  %r14            /* r14 = &B[0][j]  (walks with j)*/
        movq    %rsi, %r11            /* r11 = columns left in the row */

        /* ---- blocks of 8 columns: two 4-wide accumulators ---- */
        cmpq    $8, %r11
        jb      .Lcheck4

        .p2align 4
.Lcol8:
        vmovupd 0(%r12), %ymm2        /* C[i][j .. j+3]   */
        vmulpd  %ymm13, %ymm2, %ymm2  /* *= beta          */
        vmovupd 32(%r12), %ymm3       /* C[i][j+4 .. j+7] */
        vmulpd  %ymm13, %ymm3, %ymm3  /* *= beta          */

        movq    %r8,  %r13            /* &A[i][0]         */
        movq    %r14, %r15            /* &B[0][j]         */
        movq    %rdx, %rax            /* k counter = nk   */

        .p2align 4
.Lk8:
        vbroadcastsd 0(%r13), %ymm15  /* A[i][k] x 4          */
        vmulpd  %ymm12, %ymm15, %ymm15/* alpha*A[i][k] x 4   */
        vmovupd 0(%r15), %ymm14       /* B[k][j .. j+3]       */
        vmulpd  %ymm15, %ymm14, %ymm14
        vaddpd  %ymm14, %ymm2, %ymm2
        vmovupd 32(%r15), %ymm14      /* B[k][j+4 .. j+7]     */
        vmulpd  %ymm15, %ymm14, %ymm14
        vaddpd  %ymm14, %ymm3, %ymm3
        addq    $8, %r13              /* next element of A    */
        addq    %r10, %r15            /* next row of B        */
        decq    %rax
        jne     .Lk8

        vmovupd %ymm2, 0(%r12)
        vmovupd %ymm3, 32(%r12)
        addq    $64, %r12
        addq    $64, %r14
        subq    $8, %r11
        cmpq    $8, %r11
        jae     .Lcol8

        /* ---- one 4 column block if 4..7 columns are left ---- */
.Lcheck4:
        cmpq    $4, %r11
        jb      .Lcol1tail
.Lcol4:
        vmovupd 0(%r12), %ymm2
        vmulpd  %ymm13, %ymm2, %ymm2  /* beta * C[i][j .. j+3] */

        movq    %r8,  %r13
        movq    %r14, %r15
        movq    %rdx, %rax

        .p2align 4
.Lk4:
        vbroadcastsd 0(%r13), %ymm15
        vmulpd  %ymm12, %ymm15, %ymm15
        vmovupd 0(%r15), %ymm14
        vmulpd  %ymm15, %ymm14, %ymm14
        vaddpd  %ymm14, %ymm2, %ymm2
        addq    $8, %r13
        addq    %r10, %r15
        decq    %rax
        jne     .Lk4

        vmovupd %ymm2, 0(%r12)
        addq    $32, %r12
        addq    $32, %r14
        subq    $4, %r11

        /* ---- remaining 0..3 columns, one at a time ---- */
.Lcol1tail:
        testq   %r11, %r11
        je      .Lrowend
.Lcol1:
        vmovsd  0(%r12), %xmm5         /* C[i][j]          */
        vmulsd  %xmm1, %xmm5, %xmm5    /* beta * C[i][j]   */
        movq    %r8,  %r13
        movq    %r14, %r15
        movq    %rdx, %rax
.Lk1:
        vmovsd  0(%r13), %xmm15        /* A[i][k]              */
        vmulsd  %xmm0, %xmm15, %xmm15  /* alpha * A[i][k]      */
        vmulsd  0(%r15), %xmm15, %xmm15/* alpha*A[i][k]*B[k][j]*/
        vaddsd  %xmm15, %xmm5, %xmm5
        addq    $8, %r13
        addq    %r10, %r15
        decq    %rax
        jne     .Lk1
        vmovsd  %xmm5, 0(%r12)
        addq    $8, %r12
        addq    $8, %r14
        decq    %r11
        jne     .Lcol1

.Lrowend:
        addq    %r10, %rcx            /* next row of C          */
        leaq    (%r8,%rdx,8), %r8     /* next row of A (8*nk)   */
        decq    %rdi
        jne     .Lrow

.Ldone:
        vzeroupper
        addq    $8, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        ret

        .size   gemm, .-gemm

        .section .note.GNU-stack,"",@progbits
