/*
 *  void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D);
 *
 *  Computes   D = alpha * A * B * C + beta * D
 *
 *  A  : ni x nk   (row major)
 *  B  : nk x nj
 *  C  : nj x nl
 *  D  : ni x nl   (input + output)
 *  tmp: ni x nj   (scratch, holds alpha*A*B, one row at a time)
 *
 *  Algorithm (row by row):
 *     tmp[i,*] = alpha * ( A[i,*] * B )        (1 x nk * nk x nj)
 *     D[i,*]   = beta * D[i,*] + tmp[i,*] * C  (1 x nj * nj x nl)
 *
 *  System V AMD64:
 *     rdi=ni  rsi=nj  rdx=nk  rcx=nl  xmm0=alpha  xmm1=beta
 *     r8=tmp  r9=A    8(%rsp)=B  16(%rsp)=C  24(%rsp)=D
 */

        .text
        .globl  mm2
        .type   mm2, @function
        .p2align 4
mm2:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* stack arguments move down by 48 bytes */
        movq    56(%rsp), %rbx          /* rbx = B (base, constant) */
        movq    64(%rsp), %rbp          /* rbp = C (base, constant) */
        movq    72(%rsp), %r12          /* r12 = D (row pointer)     */

        movq    %rsi, %r13              /* r13 = nj */
        movq    %rcx, %r14              /* r14 = nl */
        movq    %rdx, %r15              /* r15 = nk */

        vbroadcastsd %xmm0, %ymm0       /* ymm0 = alpha (all lanes) */
        vbroadcastsd %xmm1, %ymm1       /* ymm1 = beta  (all lanes) */

        /* rdi = rows left; r9 = A row pointer; r8 = tmp row pointer */
        .p2align 4
.Lrow:

        /* ==========================================================
           Phase 1 :  tmp[i, 0:nj] = alpha * sum_k A[i,k] * B[k, 0:nj]
           ========================================================== */

        /* ---- 16-wide blocks ---- */
        movq    %r13, %r10
        andq    $-16, %r10              /* r10 = nj rounded down to 16 */
        xorq    %rcx, %rcx              /* j = 0 */
        jmp     .L1_16chk
        .p2align 4
.L1_16:
        vxorpd  %ymm2, %ymm2, %ymm2     /* 4 accumulators, 4 j's each */
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        movq    %r9, %rsi               /* aptr = &A[i,0]      */
        leaq    (%rbx,%rcx,8), %rdx     /* bptr = &B[0,j]      */
        movq    %r15, %r11              /* k counter = nk      */
        .p2align 4
.L1_16_k:
        vbroadcastsd (%rsi), %ymm15     /* A[i,k] -> all lanes */
        addq    $8, %rsi
        vmovupd (%rdx), %ymm6           /* B[k, j+0..3]   */
        vmulpd  %ymm15, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2
        vmovupd 32(%rdx), %ymm7         /* B[k, j+4..7]   */
        vmulpd  %ymm15, %ymm7, %ymm7
        vaddpd  %ymm7, %ymm3, %ymm3
        vmovupd 64(%rdx), %ymm8         /* B[k, j+8..11]  */
        vmulpd  %ymm15, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm4, %ymm4
        vmovupd 96(%rdx), %ymm9         /* B[k, j+12..15]  */
        vmulpd  %ymm15, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm5, %ymm5
        leaq    (%rdx,%r13,8), %rdx     /* bptr += nj  (next k row) */
        decq    %r11
        jnz     .L1_16_k
        vmulpd  %ymm0, %ymm2, %ymm2     /* * alpha */
        vmulpd  %ymm0, %ymm3, %ymm3
        vmulpd  %ymm0, %ymm4, %ymm4
        vmulpd  %ymm0, %ymm5, %ymm5
        vmovupd %ymm2, (%r8,%rcx,8)     /* tmp[i,j..] */
        vmovupd %ymm3, 32(%r8,%rcx,8)
        vmovupd %ymm4, 64(%r8,%rcx,8)
        vmovupd %ymm5, 96(%r8,%rcx,8)
        addq    $16, %rcx
.L1_16chk:
        cmpq    %r10, %rcx
        jl      .L1_16

        /* ---- 4-wide blocks ---- */
        movq    %r13, %r10
        andq    $-4, %r10               /* r10 = nj rounded down to 4 */
        jmp     .L1_4chk
        .p2align 4
.L1_4:
        vxorpd  %ymm2, %ymm2, %ymm2
        movq    %r9, %rsi
        leaq    (%rbx,%rcx,8), %rdx
        movq    %r15, %r11
        .p2align 4
.L1_4_k:
        vbroadcastsd (%rsi), %ymm15
        addq    $8, %rsi
        vmovupd (%rdx), %ymm6
        vmulpd  %ymm15, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2
        leaq    (%rdx,%r13,8), %rdx
        decq    %r11
        jnz     .L1_4_k
        vmulpd  %ymm0, %ymm2, %ymm2
        vmovupd %ymm2, (%r8,%rcx,8)
        addq    $4, %rcx
.L1_4chk:
        cmpq    %r10, %rcx
        jl      .L1_4

        /* ---- scalar tail (j % 4) ---- */
        jmp     .L1_schk
.L1_s:
        vxorpd  %xmm2, %xmm2, %xmm2     /* scalar accumulator */
        movq    %r9, %rsi
        leaq    (%rbx,%rcx,8), %rdx
        movq    %r15, %r11
        .p2align 4
.L1_s_k:
        vmovsd  (%rsi), %xmm6           /* A[i,k] */
        addq    $8, %rsi
        vmulsd  (%rdx), %xmm6, %xmm6    /* A[i,k] * B[k,j] */
        vaddsd  %xmm6, %xmm2, %xmm2
        leaq    (%rdx,%r13,8), %rdx
        decq    %r11
        jnz     .L1_s_k
        vmulsd  %xmm0, %xmm2, %xmm2     /* * alpha */
        vmovsd  %xmm2, (%r8,%rcx,8)
        incq    %rcx
.L1_schk:
        cmpq    %r13, %rcx
        jl      .L1_s

        /* ==========================================================
           Phase 2 :  D[i,*] = beta * D[i,*] + tmp[i,*] * C
           ========================================================== */

        /* ---- 16-wide blocks ---- */
        movq    %r14, %r10
        andq    $-16, %r10              /* r10 = nl rounded down to 16 */
        xorq    %rcx, %rcx              /* l = 0 */
        jmp     .L2_16chk
        .p2align 4
.L2_16:
        leaq    (%r12,%rcx,8), %rdx     /* &D[i,l] */
        vmovupd (%rdx), %ymm2           /* acc = beta * D[i,l..l+15] */
        vmovupd 32(%rdx), %ymm3
        vmovupd 64(%rdx), %ymm4
        vmovupd 96(%rdx), %ymm5
        vmulpd  %ymm1, %ymm2, %ymm2
        vmulpd  %ymm1, %ymm3, %ymm3
        vmulpd  %ymm1, %ymm4, %ymm4
        vmulpd  %ymm1, %ymm5, %ymm5
        movq    %r8, %rsi               /* tptr = &tmp[i,0] */
        leaq    (%rbp,%rcx,8), %rdx     /* cptr = &C[0,l]   */
        movq    %r13, %r11              /* j counter = nj   */
        .p2align 4
.L2_16_j:
        vbroadcastsd (%rsi), %ymm15     /* tmp[i,j] -> all lanes */
        addq    $8, %rsi
        vmovupd (%rdx), %ymm6           /* C[j, l+0..3]   */
        vmulpd  %ymm15, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2
        vmovupd 32(%rdx), %ymm7         /* C[j, l+4..7]   */
        vmulpd  %ymm15, %ymm7, %ymm7
        vaddpd  %ymm7, %ymm3, %ymm3
        vmovupd 64(%rdx), %ymm8         /* C[j, l+8..11]  */
        vmulpd  %ymm15, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm4, %ymm4
        vmovupd 96(%rdx), %ymm9         /* C[j, l+12..15] */
        vmulpd  %ymm15, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm5, %ymm5
        leaq    (%rdx,%r14,8), %rdx     /* cptr += nl (next j row) */
        decq    %r11
        jnz     .L2_16_j
        leaq    (%r12,%rcx,8), %rdx
        vmovupd %ymm2, (%rdx)           /* store D[i,l..l+15] */
        vmovupd %ymm3, 32(%rdx)
        vmovupd %ymm4, 64(%rdx)
        vmovupd %ymm5, 96(%rdx)
        addq    $16, %rcx
.L2_16chk:
        cmpq    %r10, %rcx
        jl      .L2_16

        /* ---- 4-wide blocks ---- */
        movq    %r14, %r10
        andq    $-4, %r10               /* r10 = nl rounded down to 4 */
        jmp     .L2_4chk
        .p2align 4
.L2_4:
        vmovupd (%r12,%rcx,8), %ymm2    /* acc = beta * D[i,l..l+3] */
        vmulpd  %ymm1, %ymm2, %ymm2
        movq    %r8, %rsi
        leaq    (%rbp,%rcx,8), %rdx
        movq    %r13, %r11
        .p2align 4
.L2_4_j:
        vbroadcastsd (%rsi), %ymm15
        addq    $8, %rsi
        vmovupd (%rdx), %ymm6
        vmulpd  %ymm15, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2
        leaq    (%rdx,%r14,8), %rdx
        decq    %r11
        jnz     .L2_4_j
        vmovupd %ymm2, (%r12,%rcx,8)
        addq    $4, %rcx
.L2_4chk:
        cmpq    %r10, %rcx
        jl      .L2_4

        /* ---- scalar tail (l % 4) ---- */
        jmp     .L2_schk
.L2_s:
        vmovsd  (%r12,%rcx,8), %xmm2    /* D[i,l] */
        vmulsd  %xmm1, %xmm2, %xmm2     /* beta * D[i,l] */
        movq    %r8, %rsi
        leaq    (%rbp,%rcx,8), %rdx     /* &C[0,l] */
        movq    %r13, %r11
        .p2align 4
.L2_s_j:
        vmovsd  (%rsi), %xmm6           /* tmp[i,j] */
        addq    $8, %rsi
        vmulsd  (%rdx), %xmm6, %xmm6    /* tmp[i,j] * C[j,l] */
        vaddsd  %xmm6, %xmm2, %xmm2
        leaq    (%rdx,%r14,8), %rdx
        decq    %r11
        jnz     .L2_s_j
        vmovsd  %xmm2, (%r12,%rcx,8)
        incq    %rcx
.L2_schk:
        cmpq    %r14, %rcx
        jl      .L2_s

        /* ---- next row ---- */
        leaq    (%r9,%r15,8), %r9       /* A   row += nk */
        leaq    (%r8,%r13,8), %r8       /* tmp row += nj */
        leaq    (%r12,%r14,8), %r12     /* D   row += nl */
        decq    %rdi
        jnz     .Lrow

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
