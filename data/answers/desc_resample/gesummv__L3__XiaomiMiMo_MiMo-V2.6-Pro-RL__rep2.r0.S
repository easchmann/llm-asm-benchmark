/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 * Computes:  y[i] = alpha * sum_j A[i][j]*x[j] + beta * sum_j B[i][j]*x[j]
 * A, B are n x n row-major; tmp (unused here) is scratch.
 *
 * x86-64 System V ABI:
 *   rdi = n,  xmm0 = alpha,  xmm1 = beta,
 *   rsi = A,  rdx = B,  rcx = tmp,  r8 = x,  r9 = y
 *
 * Uses SSE2 + AVX (256-bit) only; no calls, no callee-saved registers.
 */

        .text
        .globl  gesummv
        .type   gesummv, @function
        .p2align 4

gesummv:
        testq   %rdi, %rdi
        jle     .Ldone

        vmovapd %xmm0, %xmm13               /* alpha keep */
        vmovapd %xmm1, %xmm14               /* beta  keep */
        movq    %rdi, %r10                  /* rows left  */

        .p2align 4
.Louter:
        /* 4 vector accumulators (8 columns) + 2 scalar accumulators */
        vxorpd  %ymm8, %ymm8, %ymm8
        vxorpd  %ymm9, %ymm9, %ymm9
        vxorpd  %ymm10, %ymm10, %ymm10
        vxorpd  %ymm11, %ymm11, %ymm11
        vxorpd  %ymm5, %ymm5, %ymm5         /* scalar sum for A */
        vxorpd  %ymm6, %ymm6, %ymm6         /* scalar sum for B */
        movq    %rdi, %rcx                  /* columns left */
        movq    %r8, %rax                   /* x pointer    */

        cmpq    $8, %rcx
        jb      .Ltail

        .p2align 4
.Linner8:
        vmovupd (%rax), %ymm12              /* x[j..j+3]   */
        vmovupd 32(%rax), %ymm15            /* x[j+4..j+7] */
        vmovupd (%rsi), %ymm0               /* A row  lo   */
        vmovupd 32(%rsi), %ymm1             /* A row  hi   */
        vmovupd (%rdx), %ymm2               /* B row  lo   */
        vmovupd 32(%rdx), %ymm3             /* B row  hi   */
        vmulpd  %ymm12, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm1, %ymm1
        vmulpd  %ymm12, %ymm2, %ymm2
        vmulpd  %ymm15, %ymm3, %ymm3
        vaddpd  %ymm0, %ymm8, %ymm8
        vaddpd  %ymm1, %ymm9, %ymm9
        vaddpd  %ymm2, %ymm10, %ymm10
        vaddpd  %ymm3, %ymm11, %ymm11
        addq    $64, %rax
        addq    $64, %rsi
        addq    $64, %rdx
        subq    $8, %rcx
        cmpq    $8, %rcx
        jae     .Linner8

        .p2align 4
.Ltail:
        cmpq    $4, %rcx
        jb      .Lscalar
        vmovupd (%rax), %ymm12
        vmovupd (%rsi), %ymm0
        vmovupd (%rdx), %ymm2
        vmulpd  %ymm12, %ymm0, %ymm0
        vmulpd  %ymm12, %ymm2, %ymm2
        vaddpd  %ymm0, %ymm8, %ymm8
        vaddpd  %ymm2, %ymm10, %ymm10
        addq    $32, %rax
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rcx

        .p2align 4
.Lscalar:
        jrcxz   .Lreduce
.Lscalar_loop:
        vmovsd  (%rax), %xmm0               /* x[j]     */
        vmovsd  (%rsi), %xmm1               /* A[i][j]  */
        vmovsd  (%rdx), %xmm2               /* B[i][j]  */
        vmulsd  %xmm0, %xmm1, %xmm1
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  %xmm1, %xmm5, %xmm5
        vaddsd  %xmm2, %xmm6, %xmm6
        addq    $8, %rax
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rcx
        jnz     .Lscalar_loop

        .p2align 4
.Lreduce:
        /* (A*x)[i] */
        vaddpd  %ymm9, %ymm8, %ymm8
        vextractf128 $1, %ymm8, %xmm1
        vaddpd  %xmm1, %xmm8, %xmm8
        vmovhlps %xmm8, %xmm8, %xmm1
        vaddsd  %xmm1, %xmm8, %xmm8
        vaddsd  %xmm5, %xmm8, %xmm8
        vmulsd  %xmm13, %xmm8, %xmm8        /* alpha * (A*x)[i] */

        /* (B*x)[i] */
        vaddpd  %ymm11, %ymm10, %ymm10
        vextractf128 $1, %ymm10, %xmm1
        vaddpd  %xmm1, %xmm10, %xmm10
        vmovhlps %xmm10, %xmm10, %xmm1
        vaddsd  %xmm1, %xmm10, %xmm10
        vaddsd  %xmm6, %xmm10, %xmm10
        vmulsd  %xmm14, %xmm10, %xmm10      /* beta * (B*x)[i] */

        vaddsd  %xmm10, %xmm8, %xmm8
        vmovsd  %xmm8, (%r9)                /* y[i] = ...      */
        addq    $8, %r9
        decq    %r10
        jnz     .Louter

.Ldone:
        vzeroupper
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
