        .text
        .globl  mm2
        .type   mm2, @function

/*
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * SysV AMD64 ABI register/stack assignment:
 *   rdi=ni rsi=nj rdx=nk rcx=nl
 *   xmm0=alpha xmm1=beta
 *   r8=tmp  r9=A
 *   stack at entry: B at rsp+8, C at rsp+16, D at rsp+24
 *   After pushq %rbp; movq %rsp,%rbp:  B=16(%rbp) C=24(%rbp) D=32(%rbp)
 */

mm2:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $32, %rsp               /* scratch below saved regs */

        movq    %rdi, %r12              /* ni */
        movq    %rsi, %r13              /* nj */
        movq    %rdx, %r14              /* nk */
        movq    %rcx, %r15              /* nl */
        movq    %r8,  -48(%rbp)         /* tmp */
        movq    %r9,  -56(%rbp)         /* A   */
        movsd   %xmm0, -64(%rbp)        /* alpha */
        movsd   %xmm1, -72(%rbp)        /* beta  */

/* =================================================================
 * Phase 1:  tmp = alpha * (A * B)
 * ================================================================= */

        movq    -56(%rbp), %rdi         /* A row pointer */
        movq    -48(%rbp), %rsi         /* tmp row pointer */
        movq    16(%rbp), %rdx          /* B base */

        xorq    %r10, %r10              /* i = 0 */
.Lp1_i:
        xorq    %r11, %r11              /* j = 0 */
        movq    %r13, %rax
        andq    $-8, %rax               /* nj rounded down to mult of 8 */
        testq   %rax, %rax
        jz      .Lp1_tail

.Lp1_j8:                                /* --- 8 columns per step --- */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        movq    %rdx, %r8               /* &B[0][0] */
        xorq    %rbx, %rbx
.Lp1_k8:
        vbroadcastsd (%rdi,%rbx,8), %ymm2       /* A[i][k] */
        vmulpd  (%r8,%r11,8), %ymm2, %ymm3      /* B[k][j..j+3] */
        vaddpd  %ymm3, %ymm0, %ymm0
        vmulpd  32(%r8,%r11,8), %ymm2, %ymm3    /* B[k][j+4..j+7] */
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    %r13, %r8               /* next row of B */
        incq    %rbx
        cmpq    %r14, %rbx
        jl      .Lp1_k8

        vbroadcastsd -64(%rbp), %ymm2   /* alpha */
        vmulpd  %ymm2, %ymm0, %ymm0
        vmulpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm0, (%rsi,%r11,8)
        vmovupd %ymm1, 32(%rsi,%r11,8)
        addq    $8, %r11
        cmpq    %rax, %r11
        jl      .Lp1_j8

.Lp1_tail:                              /* remaining 0..7 columns */
        movq    %r13, %rax
        subq    %r11, %rax
        cmpq    $4, %rax
        jl      .Lp1_c2

        /* --- 4 columns --- */
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %rdx, %r8
        xorq    %rbx, %rbx
.Lp1_k4:
        vbroadcastsd (%rdi,%rbx,8), %ymm2
        vmulpd  (%r8,%r11,8), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    %r13, %r8
        incq    %rbx
        cmpq    %r14, %rbx
        jl      .Lp1_k4
        vbroadcastsd -64(%rbp), %ymm2
        vmulpd  %ymm2, %ymm0, %ymm0
        vmovupd %ymm0, (%rsi,%r11,8)
        addq    $4, %r11

.Lp1_c2:
        movq    %r13, %rax
        subq    %r11, %rax
        cmpq    $2, %rax
        jl      .Lp1_c1

        /* --- 2 columns --- */
        xorpd   %xmm0, %xmm0
        movq    %rdx, %r8
        xorq    %rbx, %rbx
.Lp1_k2:
        movsd   (%rdi,%rbx,8), %xmm2
        unpcklpd %xmm2, %xmm2            /* broadcast to 2 doubles */
        mulpd   (%r8,%r11,8), %xmm2
        addpd   %xmm2, %xmm0
        addq    %r13, %r8
        incq    %rbx
        cmpq    %r14, %rbx
        jl      .Lp1_k2
        movsd   -64(%rbp), %xmm2
        unpcklpd %xmm2, %xmm2
        mulpd   %xmm2, %xmm0
        movupd  %xmm0, (%rsi,%r11,8)
        addq    $2, %r11

.Lp1_c1:
        cmpq    %r13, %r11
        jge     .Lp1_next

        /* --- 1 column --- */
        xorpd   %xmm0, %xmm0
        movq    %rdx, %r8
        xorq    %rbx, %rbx
.Lp1_k1:
        movsd   (%rdi,%rbx,8), %xmm2
        mulsd   (%r8,%r11,8), %xmm2
        addsd   %xmm2, %xmm0
        addq    %r13, %r8
        incq    %rbx
        cmpq    %r14, %rbx
        jl      .Lp1_k1
        movsd   -64(%rbp), %xmm2
        mulsd   %xmm2, %xmm0
        movsd   %xmm0, (%rsi,%r11,8)

.Lp1_next:
        leaq    (%rdi,%r14,8), %rdi     /* A   += nk */
        leaq    (%rsi,%r13,8), %rsi     /* tmp += nj */
        incq    %r10
        cmpq    %r12, %r10
        jl      .Lp1_i

/* =================================================================
 * Phase 2:  D = beta * D + tmp * C
 * ================================================================= */

        movq    -48(%rbp), %rcx         /* tmp row pointer */
        movq    32(%rbp), %rsi          /* D   row pointer */
        movq    24(%rbp), %rdx          /* C   base */

        xorq    %r10, %r10              /* i = 0 */
.Lp2_i:
        xorq    %r11, %r11              /* l = 0 */
        movq    %r15, %rax
        andq    $-8, %rax
        testq   %rax, %rax
        jz      .Lp2_tail

.Lp2_l8:                                /* --- 8 columns per step --- */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        movq    %rdx, %r8               /* &C[0][0] */
        xorq    %rbx, %rbx
.Lp2_k8:
        vbroadcastsd (%rcx,%rbx,8), %ymm2       /* tmp[i][k] */
        vmulpd  (%r8,%r11,8), %ymm2, %ymm3      /* C[k][l..l+3] */
        vaddpd  %ymm3, %ymm0, %ymm0
        vmulpd  32(%r8,%r11,8), %ymm2, %ymm3    /* C[k][l+4..l+7] */
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    %r15, %r8               /* next row of C */
        incq    %rbx
        cmpq    %r13, %rbx              /* k < nj */
        jl      .Lp2_k8

        vbroadcastsd -72(%rbp), %ymm2   /* beta */
        vmovupd (%rsi,%r11,8), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        vmovupd 32(%rsi,%r11,8), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        vmovupd %ymm0, (%rsi,%r11,8)
        vmovupd %ymm1, 32(%rsi,%r11,8)
        addq    $8, %r11
        cmpq    %rax, %r11
        jl      .Lp2_l8

.Lp2_tail:                              /* remaining 0..7 columns */
        movq    %r15, %rax
        subq    %r11, %rax
        cmpq    $4, %rax
        jl      .Lp2_c2

        /* --- 4 columns --- */
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %rdx, %r8
        xorq    %rbx, %rbx
.Lp2_k4:
        vbroadcastsd (%rcx,%rbx,8), %ymm2
        vmulpd  (%r8,%r11,8), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    %r15, %r8
        incq    %rbx
        cmpq    %r13, %rbx
        jl      .Lp2_k4
        vbroadcastsd -72(%rbp), %ymm2
        vmovupd (%rsi,%r11,8), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        vmovupd %ymm0, (%rsi,%r11,8)
        addq    $4, %r11

.Lp2_c2:
        movq    %r15, %rax
        subq    %r11, %rax
        cmpq    $2, %rax
        jl      .Lp2_c1

        /* --- 2 columns --- */
        xorpd   %xmm0, %xmm0
        movq    %rdx, %r8
        xorq    %rbx, %rbx
.Lp2_k2:
        movsd   (%rcx,%rbx,8), %xmm2
        unpcklpd %xmm2, %xmm2
        mulpd   (%r8,%r11,8), %xmm2
        addpd   %xmm2, %xmm0
        addq    %r15, %r8
        incq    %rbx
        cmpq    %r13, %rbx
        jl      .Lp2_k2
        movsd   -72(%rbp), %xmm3
        unpcklpd %xmm3, %xmm3
        movupd  (%rsi,%r11,8), %xmm2
        mulpd   %xmm3, %xmm2
        addpd   %xmm2, %xmm0
        movupd  %xmm0, (%rsi,%r11,8)
        addq    $2, %r11

.Lp2_c1:
        cmpq    %r15, %r11
        jge     .Lp2_next

        /* --- 1 column --- */
        xorpd   %xmm0, %xmm0
        movq    %rdx, %r8
        xorq    %rbx, %rbx
.Lp2_k1:
        movsd   (%rcx,%rbx,8), %xmm2
        mulsd   (%r8,%r11,8), %xmm2
        addsd   %xmm2, %xmm0
        addq    %r15, %r8
        incq    %rbx
        cmpq    %r13, %rbx
        jl      .Lp2_k1
        movsd   -72(%rbp), %xmm3
        movsd   (%rsi,%r11,8), %xmm2
        mulsd   %xmm3, %xmm2
        addsd   %xmm2, %xmm0
        movsd   %xmm0, (%rsi,%r11,8)

.Lp2_next:
        leaq    (%rcx,%r13,8), %rcx     /* tmp += nj */
        leaq    (%rsi,%r15,8), %rsi     /* D   += nl */
        incq    %r10
        cmpq    %r12, %r10
        jl      .Lp2_i

        vzeroupper
        addq    $32, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm2, .-mm2
        .section .note.GNU-stack,"",@progbits
