/*
 * mm2(long ni, long nj, long nk, long nl,
 *     double alpha, double beta,
 *     double *tmp, const double *A, const double *B,
 *     const double *C, double *D)
 *
 *     tmp (ni x nj) = alpha * A(ni x nk) * B(nk x nj)
 *     D   (ni x nl) = beta  * D + tmp(ni x nj) * C(nj x nl)
 *
 * All matrices are row-major.  GNU assembler, AT&T syntax, x86-64 SysV ABI.
 * System V arguments:  rdi=ni  rsi=nj  rdx=nk  rcx=nl
 *                      xmm0=alpha  xmm1=beta
 *   [rsp+8]=tmp [rsp+16]=A [rsp+24]=B [rsp+32]=C [rsp+40]=D
 *
 * Registers used:
 *   r12 = ni   r13 = nj   r14 = nk   r15 = nl
 *   rdi/rcx = pointer to current row of A / tmp
 *   rsi     = pointer to current output row (tmp / D)
 *   rdx     = base of B / C
 *   r8      = pointer to current row of B / C
 *   rbx = k  r10 = i  r11 = j or l   rax = scratch
 */

        .text
        .globl  mm2
        .type   mm2, @function

mm2:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $24, %rsp               /* scratch: -48 = alpha, -56 = beta */

        movq    %rdi, %r12              /* ni */
        movq    %rsi, %r13              /* nj */
        movq    %rdx, %r14              /* nk */
        movq    %rcx, %r15              /* nl */
        movsd   %xmm0, -48(%rbp)        /* alpha */
        movsd   %xmm1, -56(%rbp)        /* beta  */

/* =================================================================
 * Phase 1:  tmp = alpha * (A * B)          (ni x nk) * (nk x nj)
 * ================================================================= */

        movq    24(%rbp), %rdi          /* A      (row i) */
        movq    16(%rbp), %rsi          /* tmp    (row i) */
        movq    32(%rbp), %rdx          /* B      (base)  */

        xorq    %r10, %r10              /* i = 0 */
.Lp1_i:
        xorq    %r11, %r11              /* j = 0 */
        movq    %r13, %rax
        andq    $-8, %rax               /* %rax = nj & ~7 */
        testq   %rax, %rax
        jz      .Lp1_tail

.Lp1_j8:                                /* --- 8 columns per step --- */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        movq    %rdx, %r8               /* &B[k][0], k = 0 */
        xorq    %rbx, %rbx
.Lp1_k8:
        vbroadcastsd (%rdi,%rbx,8), %ymm2       /* A[i][k] */
        vmulpd  (%r8,%r11,8), %ymm2, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        vmulpd  32(%r8,%r11,8), %ymm2, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    %r13, %r8               /* next row of B */
        incq    %rbx
        cmpq    %r14, %rbx              /* k < nk */
        jl      .Lp1_k8

        vbroadcastsd -48(%rbp), %ymm2   /* alpha */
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
        vbroadcastsd -48(%rbp), %ymm2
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
        movsd   -48(%rbp), %xmm2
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
        movsd   -48(%rbp), %xmm2
        mulsd   %xmm2, %xmm0
        movsd   %xmm0, (%rsi,%r11,8)

.Lp1_next:
        leaq    (%rdi,%r14,8), %rdi     /* A   += nk */
        leaq    (%rsi,%r13,8), %rsi     /* tmp += nj */
        incq    %r10
        cmpq    %r12, %r10              /* i < ni */
        jl      .Lp1_i

/* =================================================================
 * Phase 2:  D = beta * D + tmp * C         (ni x nj) * (nj x nl)
 * ================================================================= */

        movq    16(%rbp), %rcx          /* tmp (row i) */
        movq    48(%rbp), %rsi          /* D   (row i) */
        movq    32(%rbp), %rdx          /* C   (base)  */

        xorq    %r10, %r10              /* i = 0 */
.Lp2_i:
        xorq    %r11, %r11              /* l = 0 */
        movq    %r15, %rax
        andq    $-8, %rax               /* %rax = nl & ~7 */
        testq   %rax, %rax
        jz      .Lp2_tail

.Lp2_l8:                                /* --- 8 columns per step --- */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        movq    %rdx, %r8               /* &C[k][0], k = 0 */
        xorq    %rbx, %rbx
.Lp2_k8:
        vbroadcastsd (%rcx,%rbx,8), %ymm2       /* tmp[i][k] */
        vmulpd  (%r8,%r11,8), %ymm2, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        vmulpd  32(%r8,%r11,8), %ymm2, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    %r15, %r8               /* next row of C */
        incq    %rbx
        cmpq    %r13, %rbx              /* k < nj */
        jl      .Lp2_k8

        vbroadcastsd -56(%rbp), %ymm2   /* beta */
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
        vbroadcastsd -56(%rbp), %ymm2   /* beta */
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
        movsd   -56(%rbp), %xmm3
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
        movsd   -56(%rbp), %xmm3
        movsd   (%rsi,%r11,8), %xmm2
        mulsd   %xmm3, %xmm2
        addsd   %xmm2, %xmm0
        movsd   %xmm0, (%rsi,%r11,8)

.Lp2_next:
        leaq    (%rcx,%r13,8), %rcx     /* tmp += nj */
        leaq    (%rsi,%r15,8), %rsi     /* D   += nl */
        incq    %r10
        cmpq    %r12, %r10              /* i < ni */
        jl      .Lp2_i

        vzeroupper
        addq    $24, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm2, .-mm2
        .section .note.GNU-stack,"",@progbits
