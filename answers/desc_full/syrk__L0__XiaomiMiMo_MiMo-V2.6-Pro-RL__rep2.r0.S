/*
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A);
 *
 * C : n x n, row-major  (only lower triangle j <= i is touched)
 * A : n x m, row-major
 *
 *   for i = 0..n-1
 *       for j = 0..i      C[i,j] *= beta
 *       for k = 0..m-1
 *           for j = 0..i  C[i,j] += (alpha * A[i,k]) * A[j,k]
 *
 * Implementation: for every row i the whole lower part of row i is scaled
 * by beta first (vectorised over 4 doubles).  Then the update
 *
 *        C[i,j] += sum_k alpha*A[i,k]*A[j,k]      (j = 0..i)
 *
 * is done four rows of j at a time: four AVX accumulators (each holding
 * four independent partial sums over k) are fed from a single read of row
 * i, and the results are added to the four consecutive C[i,j] elements at
 * the end.  Any trailing k's (m not a multiple of 4) and the trailing
 * 1..3 rows of j are handled with scalar adds folded into the same
 * accumulators, so no out-of-range vector accesses are ever made.
 *
 * Instructions used: AVX (SSE2 subset) only, no AVX-512, no calls.
 */

        .text
        .globl  syrk
        .type   syrk, @function
        .p2align 4
syrk:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /*  System V args:  rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta,
         *                  rdx = C, rcx = A
         *
         *  r8  = i                 r9  = counter
         *  rbp = &C[i][0]          r11 = 8*n   (C row stride)
         *  rbx = &A[i][0]          r12 = 8*m   (A row stride)
         *  r13 = &A[j0][0]         r15 = &C[i][j0]
         *  rax, r14, rdx, r10      scratch
         */
        vbroadcastsd    %xmm0, %ymm15           /* alpha x4 */
        vbroadcastsd    %xmm1, %ymm14           /* beta  x4 */
        leaq    (,%rdi,8), %r11
        leaq    (,%rsi,8), %r12
        movq    %rdx, %rbp
        movq    %rcx, %rbx
        xorl    %r8d, %r8d

.Li_loop:
        /* ============ C[i, 0..i] *= beta ============ */
        leaq    1(%r8), %r9                     /* count = i+1 */
        movq    %rbp, %rax
        .p2align 4
.Lbeta4:
        cmpq    $4, %r9
        jl      .Lbeta2
        vmovupd (%rax), %ymm0
        vmulpd  %ymm14, %ymm0, %ymm0
        vmovupd %ymm0, (%rax)
        addq    $32, %rax
        subq    $4, %r9
        jmp     .Lbeta4
.Lbeta2:
        cmpq    $2, %r9
        jl      .Lbeta1
        vmovsd  (%rax), %xmm0
        vmulsd  %xmm14, %xmm0, %xmm0
        vmovsd  %xmm0, (%rax)
        vmovsd  8(%rax), %xmm0
        vmulsd  %xmm14, %xmm0, %xmm0
        vmovsd  %xmm0, 8(%rax)
        addq    $16, %rax
        subq    $2, %r9
.Lbeta1:
        testq   %r9, %r9
        jz      .Lbeta_done
        vmovsd  (%rax), %xmm0
        vmulsd  %xmm14, %xmm0, %xmm0
        vmovsd  %xmm0, (%rax)
.Lbeta_done:

        /* ============ C[i,j] += alpha*A[i,:]*A[j,:], j = 0..i ============ */
        movq    %rcx, %r13                      /* row j0 = row 0 */
        movq    %rbp, %r15                      /* &C[i][0]       */
        leaq    1(%r8), %r9                     /* rows left = i+1 */
        jmp     .Lb4_test

        .p2align 4
.Lb4:
        /* ---------- block of 4 rows j0..j0+3 ---------- */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %xmm8, %xmm8, %xmm8
        vxorpd  %xmm9, %xmm9, %xmm9
        vxorpd  %xmm10, %xmm10, %xmm10
        vxorpd  %xmm11, %xmm11, %xmm11

        movq    %rbx, %rax                      /* &A[i][k]  */
        movq    %r13, %r14                      /* &A[j0][k] */
        movq    %rsi, %r10
        shrq    $2, %r10                        /* full 4-wide k chunks */
        testq   %r10, %r10
        jz      .Lb4_tail

        .p2align 4
.Lb4_k4:
        vmovupd (%rax), %ymm4
        vmulpd  %ymm15, %ymm4, %ymm4            /* alpha * A[i,k..k+3] */
        vmovupd (%r14), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmovupd (%r14,%r12,1), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        leaq    (%r14,%r12,2), %rdx
        vmovupd (%rdx), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        vmovupd (%rdx,%r12,1), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3
        addq    $32, %rax
        addq    $32, %r14
        decq    %r10
        jnz     .Lb4_k4

.Lb4_tail:
        movq    %rsi, %rdx
        andq    $3, %rdx                        /* m & 3 remaining k's */
        jz      .Lb4_store
.Lb4_tail_loop:
        vmovsd  (%rax), %xmm6
        vmulsd  %xmm15, %xmm6, %xmm6            /* v = alpha*A[i,k] */
        vmovsd  (%r14), %xmm7
        vmulsd  %xmm6, %xmm7, %xmm7
        vaddsd  %xmm7, %xmm8, %xmm8
        vmovsd  (%r14,%r12,1), %xmm7
        vmulsd  %xmm6, %xmm7, %xmm7
        vaddsd  %xmm7, %xmm9, %xmm9
        leaq    (%r14,%r12,2), %r10
        vmovsd  (%r10), %xmm7
        vmulsd  %xmm6, %xmm7, %xmm7
        vaddsd  %xmm7, %xmm10, %xmm10
        vmovsd  (%r10,%r12,1), %xmm7
        vmulsd  %xmm6, %xmm7, %xmm7
        vaddsd  %xmm7, %xmm11, %xmm11
        addq    $8, %rax
        addq    $8, %r14
        decq    %rdx
        jnz     .Lb4_tail_loop

.Lb4_store:
        vextractf128 $1, %ymm0, %xmm6
        vaddpd  %xmm6, %xmm0, %xmm6
        vhaddpd %xmm6, %xmm6, %xmm6
        vaddsd  %xmm8, %xmm6, %xmm6
        vaddsd  (%r15), %xmm6, %xmm6
        vmovsd  %xmm6, (%r15)

        vextractf128 $1, %ymm1, %xmm6
        vaddpd  %xmm6, %xmm1, %xmm6
        vhaddpd %xmm6, %xmm6, %xmm6
        vaddsd  %xmm9, %xmm6, %xmm6
        vaddsd  8(%r15), %xmm6, %xmm6
        vmovsd  %xmm6, 8(%r15)

        vextractf128 $1, %ymm2, %xmm6
        vaddpd  %xmm6, %xmm2, %xmm6
        vhaddpd %xmm6, %xmm6, %xmm6
        vaddsd  %xmm10, %xmm6, %xmm6
        vaddsd  16(%r15), %xmm6, %xmm6
        vmovsd  %xmm6, 16(%r15)

        vextractf128 $1, %ymm3, %xmm6
        vaddpd  %xmm6, %xmm3, %xmm6
        vhaddpd %xmm6, %xmm6, %xmm6
        vaddsd  %xmm11, %xmm6, %xmm6
        vaddsd  24(%r15), %xmm6, %xmm6
        vmovsd  %xmm6, 24(%r15)

        addq    $32, %r15
        leaq    (,%r12,4), %rax
        addq    %rax, %r13
        subq    $4, %r9
.Lb4_test:
        cmpq    $4, %r9
        jge     .Lb4

        /* ---------- remaining 1..3 rows, one at a time ---------- */
.Lrest:
        testq   %r9, %r9
        jz      .Li_next

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %xmm8, %xmm8, %xmm8
        movq    %rbx, %rax
        movq    %r13, %r14
        movq    %rsi, %r10
        shrq    $2, %r10
        testq   %r10, %r10
        jz      .Lb1_tail
        .p2align 4
.Lb1_k4:
        vmovupd (%rax), %ymm4
        vmulpd  %ymm15, %ymm4, %ymm4
        vmovupd (%r14), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        addq    $32, %rax
        addq    $32, %r14
        decq    %r10
        jnz     .Lb1_k4

.Lb1_tail:
        movq    %rsi, %rdx
        andq    $3, %rdx
        jz      .Lb1_store
.Lb1_tail_loop:
        vmovsd  (%rax), %xmm6
        vmulsd  %xmm15, %xmm6, %xmm6
        vmovsd  (%r14), %xmm7
        vmulsd  %xmm6, %xmm7, %xmm7
        vaddsd  %xmm7, %xmm8, %xmm8
        addq    $8, %rax
        addq    $8, %r14
        decq    %rdx
        jnz     .Lb1_tail_loop

.Lb1_store:
        vextractf128 $1, %ymm0, %xmm6
        vaddpd  %xmm6, %xmm0, %xmm6
        vhaddpd %xmm6, %xmm6, %xmm6
        vaddsd  %xmm8, %xmm6, %xmm6
        vaddsd  (%r15), %xmm6, %xmm6
        vmovsd  %xmm6, (%r15)

        addq    %r12, %r13
        addq    $8, %r15
        decq    %r9
        jmp     .Lrest

.Li_next:
        addq    %r12, %rbx                      /* next row of A */
        addq    %r11, %rbp                      /* next row of C */
        incq    %r8
        cmpq    %rdi, %r8
        jl      .Li_loop

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
