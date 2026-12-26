/*
 * void gemm(long ni, long nj, long nk,
 *           double alpha, double beta,
 *           double *C, const double *A, const double *B);
 *
 * Row-major:
 *      A is ni x nk, B is nk x nj, C is ni x nj
 *
 * Computes for every i:
 *      C[i,:] = beta * C[i,:] + alpha * sum_k A[i,k] * B[k,:]
 *
 * Each element of C is processed as
 *      t = beta * C[i,j];
 *      for (k = 0; k < nk; k++) t += (alpha * A[i,k]) * B[k,j];
 *      C[i,j] = t;
 * i.e. exactly the same sequence of IEEE double operations as the
 * reference C loop, so results are bit identical (no FMA is used).
 *
 * Inner structure: 16 columns of C are held in four ymm accumulators
 * while k runs through the row, so every C element is loaded once and
 * stored once per row of C.  A tail of at most 15 columns is handled
 * with scalar SSE2 code.
 */

        .text
        .globl  gemm
        .type   gemm, @function
gemm:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* System V AMD64:
         *   rdi = ni, rsi = nj, rdx = nk
         *   xmm0 = alpha, xmm1 = beta
         *   rcx = C , r8 = A , r9 = B                     */

        movq    %rdi, %r12              /* i counter = ni          */
        movq    %rsi, %r13              /* r13 = nj                */
        movq    %rdx, %rbx              /* rbx = nk                */
        movq    %rcx, %r14              /* r14 = C row pointer     */
        movq    %r8,  %r15              /* r15 = A row pointer     */
        movq    %r9,  %rbp              /* rbp = B base pointer    */

        movapd  %xmm0, %xmm13           /* xmm13 = alpha           */
        movapd  %xmm1, %xmm12           /* xmm12 = beta            */
        vbroadcastsd %xmm1, %ymm14      /* ymm14 = beta x 4        */

        leaq    0(,%r13,8), %rdi        /* rdi = nj*8 (row stride) */

        testq   %r12, %r12
        jz      .Ldone

        .p2align 4
.Lrow:
        movq    %r13, %r8
        shrq    $4, %r8                 /* number of 16-wide tiles */
        movq    %r14, %r9               /* C tile pointer          */
        movq    %rbp, %rcx              /* B tile pointer base     */
        testq   %r8, %r8
        jz      .Ltail

        .p2align 4
.Ltile:
        /* accumulators = beta * C[i, j .. j+15]                  */
        vmulpd  (%r9),   %ymm14, %ymm0
        vmulpd  32(%r9), %ymm14, %ymm1
        vmulpd  64(%r9), %ymm14, %ymm2
        vmulpd  96(%r9), %ymm14, %ymm3

        movq    %rbx, %rdx              /* k counter = nk          */
        movq    %rcx, %r10              /* B pointer for this tile */
        movq    %r15, %r11              /* A pointer               */

        .p2align 4
.Lk:
        vmulsd  (%r11), %xmm13, %xmm10  /* ax = alpha * A[i,k]     */
        vbroadcastsd %xmm10, %ymm8      /* ymm8 = ax in 4 lanes    */

        vmulpd  (%r10),   %ymm8, %ymm4
        vmulpd  32(%r10), %ymm8, %ymm5
        vmulpd  64(%r10), %ymm8, %ymm6
        vmulpd  96(%r10), %ymm8, %ymm7

        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3

        addq    %rdi, %r10              /* next row of B           */
        addq    $8, %r11                /* next element of A       */
        decq    %rdx
        jnz     .Lk

        vmovupd %ymm0, (%r9)
        vmovupd %ymm1, 32(%r9)
        vmovupd %ymm2, 64(%r9)
        vmovupd %ymm3, 96(%r9)

        addq    $128, %r9               /* next C tile             */
        addq    $128, %rcx              /* next B tile             */
        decq    %r8
        jnz     .Ltile

.Ltail:
        movq    %r13, %rax
        andq    $15, %rax               /* rax = nt (0..15)        */
        jz      .Lnext

        movq    %r13, %rcx
        andq    $-16, %rcx
        leaq    (%r14,%rcx,8), %r10     /* C tail base             */
        leaq    (%rbp,%rcx,8), %r11     /* B tail base (k = 0)     */

        /* C_tail *= beta */
        movq    %r10, %rsi
        movq    %rax, %rdx
1:
        vmulsd  (%rsi), %xmm12, %xmm10
        vmovsd  %xmm10, (%rsi)
        addq    $8, %rsi
        decq    %rdx
        jnz     1b

        /* C_tail += alpha * A[i,k] * B[k, tail] */
        movq    %r15, %r8               /* A pointer               */
        movq    %r11, %r9               /* B tail pointer (moving) */
        movq    %rbx, %rdx              /* k counter               */
.Lktail:
        vmulsd  (%r8), %xmm13, %xmm2    /* ax = alpha * A[i,k]     */
        addq    $8, %r8
        movq    %rax, %rcx              /* j counter = nt          */
.Ljtail:
        vmulsd  -8(%r9,%rcx,8), %xmm2, %xmm10
        vaddsd  -8(%r10,%rcx,8), %xmm10, %xmm10
        vmovsd  %xmm10, -8(%r10,%rcx,8)
        decq    %rcx
        jnz     .Ljtail
        addq    %rdi, %r9               /* next row of B           */
        decq    %rdx
        jnz     .Lktail

.Lnext:
        addq    %rdi, %r14              /* next row of C           */
        leaq    (%r15,%rbx,8), %r15     /* next row of A           */
        decq    %r12
        jnz     .Lrow

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   gemm, .-gemm
