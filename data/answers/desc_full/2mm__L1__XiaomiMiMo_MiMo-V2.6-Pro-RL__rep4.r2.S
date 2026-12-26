        .text
        .globl  mm2
        .type   mm2, @function

/*
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D);
 *
 *   tmp(i,j) = alpha * sum_k A(i,k) * B(k,j)      (A: ni x nk, B: nk x nj)
 *   D(i,l)   = beta  * D(i,l) + sum_k tmp(i,k)*C(k,l)
 *                                              (C: nj x nl, D: ni x nl)
 *
 * All matrices are row-major: element (i,j) of a matrix with c columns
 * is stored at index i*c + j.
 *
 * SysV AMD64 argument assignment at entry:
 *   rdi = ni   rsi = nj   rdx = nk   rcx = nl
 *   xmm0 = alpha   xmm1 = beta
 *   r8 = tmp   r9 = A
 *   8(%rsp) = B   16(%rsp) = C   24(%rsp) = D
 *
 * After "pushq %rbp; movq %rsp,%rbp":
 *   8(%rbp) = return address
 *   16(%rbp) = B   24(%rbp) = C   32(%rbp) = D
 *
 * Scratch area after the prologue (rsp = rbp-96):
 *   -96(%rbp) alpha, -88(%rbp) beta, -80(%rbp) tmp,
 *   -72(%rbp) A, -64(%rbp) B, -56(%rbp) C, -48(%rbp) D
 * (saved regs occupy rbp-8 ... rbp-40)
 */

mm2:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $56, %rsp               /* scratch: rbp-96 .. rbp-40 */

        movq    %rdi, %r12              /* r12 = ni */
        movq    %rsi, %r13              /* r13 = nj */
        movq    %rdx, %r14              /* r14 = nk */
        movq    %rcx, %r15              /* r15 = nl */

        movsd   %xmm0, -96(%rbp)        /* alpha */
        movsd   %xmm1, -88(%rbp)        /* beta  */
        movq    %r8, -80(%rbp)          /* tmp */
        movq    %r9, -72(%rbp)          /* A   */
        movq    16(%rbp), %rax          /* B   */
        movq    %rax, -64(%rbp)
        movq    24(%rbp), %rax          /* C   */
        movq    %rax, -56(%rbp)
        movq    32(%rbp), %rax          /* D   */
        movq    %rax, -48(%rbp)

        vbroadcastsd -96(%rbp), %ymm7   /* ymm7 = alpha */
        vbroadcastsd -88(%rbp), %ymm6   /* ymm6 = beta  */

/* =================================================================
 * Phase 1:  tmp = alpha * (A * B)
 *
 *   rdi = A row pointer (moves down rows of A)
 *   rsi = tmp row pointer (moves down rows of tmp)
 *   rdx = B base (constant)
 *   rbx = i,  r10 = j,  r11 = k
 * ================================================================= */

        movq    -72(%rbp), %rdi         /* A row pointer   */
        movq    -80(%rbp), %rsi         /* tmp row pointer */
        movq    -64(%rbp), %rdx         /* B base          */

        xorq    %rbx, %rbx              /* i = 0 */
.L1_i:
        xorq    %r10, %r10              /* j = 0 */

        movq    %r13, %rax
        andq    $-8, %rax               /* j limit for 8-wide steps */
        testq   %rax, %rax
        jz      .L1_rest

/* ----- 8 columns at a time ------------------------------------- */
.L1_j8:
        vxorpd  %ymm0, %ymm0, %ymm0     /* acc0 = 0 */
        vxorpd  %ymm1, %ymm1, %ymm1     /* acc1 = 0 */
        movq    %rdx, %r8               /* B base */
        xorq    %r11, %r11              /* k = 0 */
.L1_k8:
        vbroadcastsd (%rdi,%r11,8), %ymm2       /* A[i][k] */
        vmulpd  (%r8,%r10,8), %ymm2, %ymm3      /* B[k][j..j+3] * A[i][k] */
        vaddpd  %ymm3, %ymm0, %ymm0
        vmulpd  32(%r8,%r10,8), %ymm2, %ymm3    /* B[k][j+4..j+7] * A[i][k] */
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    %r13, %r8               /* next row of B */
        incq    %r11
        cmpq    %r14, %r11
        jl      .L1_k8

        vmulpd  %ymm7, %ymm0, %ymm0     /* * alpha */
        vmulpd  %ymm7, %ymm1, %ymm1
        vmovupd %ymm0, (%rsi,%r10,8)    /* tmp[i][j..j+3]   */
        vmovupd %ymm1, 32(%rsi,%r10,8)  /* tmp[i][j+4..j+7] */
        addq    $8, %r10
        cmpq    %rax, %r10
        jl      .L1_j8

/* ----- remaining 0..7 columns ---------------------------------- */
.L1_rest:
        movq    %r13, %rax
        subq    %r10, %rax              /* remaining = nj - j */
        cmpq    $4, %rax
        jl      .L1_r2

        /* 4 columns */
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %rdx, %r8
        xorq    %r11, %r11
.L1_k4:
        vbroadcastsd (%rdi,%r11,8), %ymm2
        vmulpd  (%r8,%r10,8), %ymm2, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        addq    %r13, %r8
        incq    %r11
        cmpq    %r14, %r11
        jl      .L1_k4
        vmulpd  %ymm7, %ymm0, %ymm0
        vmovupd %ymm0, (%rsi,%r10,8)
        addq    $4, %r10

.L1_r2:
        movq    %r13, %rax
        subq    %r10, %rax
        cmpq    $2, %rax
        jl      .L1_r1

        /* 2 columns */
        pxor    %xmm0, %xmm0
        movq    %rdx, %r8
        xorq    %r11, %r11
.L1_k2:
        movsd   (%rdi,%r11,8), %xmm2
        unpcklpd %xmm2, %xmm2           /* broadcast to 2 doubles */
        mulpd   (%r8,%r10,8), %xmm2
        addpd   %xmm2, %xmm0
        addq    %r13, %r8
        incq    %r11
        cmpq    %r14, %r11
        jl      .L1_k2
        mulpd   %xmm7, %xmm0            /* * alpha */
        movupd  %xmm0, (%rsi,%r10,8)
        addq    $2, %r10

.L1_r1:
        cmpq    %r13, %r10
        jge     .L1_next

        /* 1 column */
        pxor    %xmm0, %xmm0
        movq    %rdx, %r8
        xorq    %r11, %r11
.L1_k1:
        movsd   (%rdi,%r11,8), %xmm2
        mulsd   (%r8,%r10,8), %xmm2
        addsd   %xmm2, %xmm0
        addq    %r13, %r8
        incq    %r11
        cmpq    %r14, %r11
        jl      .L1_k1
        mulsd   %xmm7, %xmm0            /* * alpha */
        movsd   %xmm0, (%rsi,%r10,8)

.L1_next:
        leaq    (%rdi,%r14,8), %rdi     /* next row of A   */
        leaq    (%rsi,%r13,8), %rsi     /* next row of tmp */
        incq    %rbx
        cmpq    %r12, %rbx
        jl      .L1_i

/* =================================================================
 * Phase 2:  D = beta * D + tmp * C
 *
 *   rdi = tmp row pointer (moves down rows of tmp)
 *   rsi = D   row pointer (moves down rows of D)
 *   rdx = C   base (constant)
 *   rbx = i,  r10 = l,  r11 = k
 * ================================================================= */

        movq    -80(%rbp), %rdi         /* tmp row pointer */
        movq    -48(%rbp), %rsi         /* D   row pointer */
        movq    -56(%rbp), %rdx         /* C base */

        xorq    %rbx, %rbx              /* i = 0 */
.L2_i:
        xorq    %r10, %r10              /* l = 0 */

        movq    %r15, %rax
        andq    $-8, %rax               /* l limit for 8-wide steps */
        testq   %rax, %rax
        jz      .L2_rest

/* ----- 8 columns at a time ------------------------------------- */
.L2_l8:
        vxorpd  %ymm0, %ymm0, %ymm0     /* acc0 = 0 */
        vxorpd  %ymm1, %ymm1, %ymm1     /* acc1 = 0 */
        movq    %rdx, %r8               /* C base */
        xorq    %r11, %r11              /* k = 0 */
.L2_k8:
        vbroadcastsd (%rdi,%r11,8), %ymm2       /* tmp[i][k] */
        vmulpd  (%r8,%r10,8), %ymm2, %ymm3      /* C[k][l..l+3] * tmp[i][k] */
        vaddpd  %ymm3, %ymm0, %ymm0
        vmulpd  32(%r8,%r10,8), %ymm2, %ymm3    /* C[k][l+4..l+7] * tmp[i][k] */
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    %r15, %r8               /* next row of C */
        incq    %r11
        cmpq    %r13, %r11              /* k < nj */
        jl      .L2_k8

        vmovupd (%rsi,%r10,8), %ymm3    /* D[i][l..l+3] */
        vmulpd  %ymm6, %ymm3, %ymm3     /* * beta       */
        vaddpd  %ymm3, %ymm0, %ymm0     /* + sum        */
        vmovupd 32(%rsi,%r10,8), %ymm3  /* D[i][l+4..l+7] */
        vmulpd  %ymm6, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        vmovupd %ymm0, (%rsi,%r10,8)    /* write back */
        vmovupd %ymm1, 32(%rsi,%r10,8)
        addq    $8, %r10
        cmpq    %rax, %r10
        jl      .L2_l8

/* ----- remaining 0..7 columns ---------------------------------- */
.L2_rest:
        movq    %r15, %rax
        subq    %r10, %rax              /* remaining = nl - l */
        cmpq    $4, %rax
        jl      .L2_r2

        /* 4 columns */
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %rdx, %r8
        xorq    %r11, %r11
.L2_k4:
        vbroadcastsd (%rdi,%r11,8), %ymm2
        vmulpd  (%r8,%r10,8), %ymm2, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        addq    %r15, %r8
        incq    %r11
        cmpq    %r13, %r11
        jl      .L2_k4
        vmovupd (%rsi,%r10,8), %ymm3
        vmulpd  %ymm6, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        vmovupd %ymm0, (%rsi,%r10,8)
        addq    $4, %r10

.L2_r2:
        movq    %r15, %rax
        subq    %r10, %rax
        cmpq    $2, %rax
        jl      .L2_r1

        /* 2 columns */
        pxor    %xmm0, %xmm0
        movq    %rdx, %r8
        xorq    %r11, %r11
.L2_k2:
        movsd   (%rdi,%r11,8), %xmm2
        unpcklpd %xmm2, %xmm2
        mulpd   (%r8,%r10,8), %xmm2
        addpd   %xmm2, %xmm0
        addq    %r15, %r8
        incq    %r11
        cmpq    %r13, %r11
        jl      .L2_k2
        movupd  (%rsi,%r10,8), %xmm3
        mulpd   %xmm6, %xmm3            /* * beta */
        addpd   %xmm3, %xmm0            /* + sum  */
        movupd  %xmm0, (%rsi,%r10,8)
        addq    $2, %r10

.L2_r1:
        cmpq    %r15, %r10
        jge     .L2_next

        /* 1 column */
        pxor    %xmm0, %xmm0
        movq    %rdx, %r8
        xorq    %r11, %r11
.L2_k1:
        movsd   (%rdi,%r11,8), %xmm2
        mulsd   (%r8,%r10,8), %xmm2
        addsd   %xmm2, %xmm0
        addq    %r15, %r8
        incq    %r11
        cmpq    %r13, %r11
        jl      .L2_k1
        movsd   (%rsi,%r10,8), %xmm3
        mulsd   %xmm6, %xmm3            /* * beta */
        addsd   %xmm3, %xmm0            /* + sum  */
        movsd   %xmm0, (%rsi,%r10,8)

.L2_next:
        leaq    (%rdi,%r13,8), %rdi     /* next row of tmp */
        leaq    (%rsi,%r15,8), %rsi     /* next row of D   */
        incq    %rbx
        cmpq    %r12, %rbx
        jl      .L2_i

        vzeroupper
        addq    $56, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm2, .-mm2
        .section .note.GNU-stack,"",@progbits
