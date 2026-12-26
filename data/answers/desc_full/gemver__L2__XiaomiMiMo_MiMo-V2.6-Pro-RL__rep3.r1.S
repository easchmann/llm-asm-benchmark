/*
 * ---------------------------------------------------------------------
 * void gemver(long n,
 *             double alpha, double beta,
 *             double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x,
 *             const double *y, const double *z);
 *
 *      A = A + u1*v1^T + u2*v2^T      (n x n, row major)
 *      x = x + beta*A^T*y + z
 *      w = w + alpha*A*x
 *
 * System V AMD64 ABI on entry:
 *   rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A,
 *   rdx = u1, rcx = v1, r8 = u2, r9 = v2
 *   8(%rsp) = w, 16(%rsp) = x, 24(%rsp) = y, 32(%rsp) = z
 *
 * AVX / AVX2 only (no FMA, no AVX-512), no other function is called,
 * no callee-saved register is touched.
 * ---------------------------------------------------------------------
 */

        .text
        .globl  gemver
        .type   gemver, @function

gemver:
        subq    $176, %rsp

        vmovsd  %xmm0,   8(%rsp)          /* alpha               */
        vmovsd  %xmm1,  16(%rsp)          /* beta                */
        movq    %rdi,   24(%rsp)          /* n                   */
        movq    %rsi,   32(%rsp)          /* A                   */
        movq    %rdx,   40(%rsp)          /* u1                  */
        movq    %rcx,   48(%rsp)          /* v1                  */
        movq    %r8,    56(%rsp)          /* u2                  */
        movq    %r9,    64(%rsp)          /* v2                  */
        movq    184(%rsp), %rax           /* w  (stack arg)      */
        movq    %rax,   72(%rsp)
        movq    192(%rsp), %rax           /* x                   */
        movq    %rax,   80(%rsp)
        movq    200(%rsp), %rax           /* y                   */
        movq    %rax,   88(%rsp)
        movq    208(%rsp), %rax           /* z                   */
        movq    %rax,   96(%rsp)

/* =====================================================================
 * 1) A(i,j) += u1(i)*v1(j) + u2(i)*v2(j)
 * ===================================================================== */
        movq    24(%rsp), %rdi            /* n                   */
        movq    32(%rsp), %rsi            /* row pointer into A  */
        movq    40(%rsp), %rdx            /* u1 pointer          */
        movq    56(%rsp), %rcx            /* u2 pointer          */
        movq    48(%rsp), %r8             /* v1 base             */
        movq    64(%rsp), %r9             /* v2 base             */
        movq    %rdi, %r11                /* rows left           */

        .p2align 4
.Lp1_rows:
        vbroadcastsd (%rdx), %ymm0        /* u1(i)               */
        vbroadcastsd (%rcx), %ymm1        /* u2(i)               */

        movq    %rdi, %rax
        shrq    $2, %rax                  /* n / 4 vectors       */
        xorq    %r10, %r10                /* element index       */
        testq   %rax, %rax
        jz      .Lp1_tail

        .p2align 4
.Lp1_vec:
        vmovupd (%r8,%r10,8), %ymm2       /* v1(j..j+3)          */
        vmulpd  %ymm0, %ymm2, %ymm2
        vmovupd (%r9,%r10,8), %ymm3       /* v2(j..j+3)          */
        vmulpd  %ymm1, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  (%rsi,%r10,8), %ymm2, %ymm2
        vmovupd %ymm2, (%rsi,%r10,8)
        addq    $4, %r10
        decq    %rax
        jnz     .Lp1_vec

.Lp1_tail:
        cmpq    %rdi, %r10
        jge     .Lp1_next
.Lp1_scal:
        vmovsd  (%r8,%r10,8), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  (%r9,%r10,8), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vaddsd  (%rsi,%r10,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%rsi,%r10,8)
        addq    $1, %r10
        cmpq    %rdi, %r10
        jl      .Lp1_scal

.Lp1_next:
        addq    $8, %rdx
        addq    $8, %rcx
        leaq    (%rsi,%rdi,8), %rsi       /* next row of A       */
        decq    %r11
        jnz     .Lp1_rows

/* =====================================================================
 * 2) x = x + beta*A^T*y + z
 *    (x accumulates beta*A^T*y row by row, then z is added)
 * ===================================================================== */
        movq    24(%rsp), %rdi            /* n                   */
        movq    32(%rsp), %rsi            /* row pointer into A  */
        movq    88(%rsp), %rdx            /* y pointer           */
        movq    80(%rsp), %rcx            /* x base              */
        vmovsd  16(%rsp), %xmm7           /* beta                */
        movq    %rdi, %r11                /* rows left           */

        .p2align 4
.Lp2_rows:
        vmovsd  (%rdx), %xmm0
        vmulsd  %xmm7, %xmm0, %xmm0       /* beta*y(i)           */
        vbroadcastsd %xmm0, %ymm0

        movq    %rdi, %rax
        shrq    $2, %rax
        xorq    %r8, %r8
        testq   %rax, %rax
        jz      .Lp2_tail

        .p2align 4
.Lp2_vec:
        vmovupd (%rcx,%r8,8), %ymm1       /* x(j..j+3)           */
        vmovupd (%rsi,%r8,8), %ymm2       /* A(i,j..j+3)         */
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%rcx,%r8,8)
        addq    $4, %r8
        decq    %rax
        jnz     .Lp2_vec

.Lp2_tail:
        cmpq    %rdi, %r8
        jge     .Lp2_next
.Lp2_scal:
        vmovsd  (%rcx,%r8,8), %xmm1
        vmovsd  (%rsi,%r8,8), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        vmovsd  %xmm1, (%rcx,%r8,8)
        addq    $1, %r8
        cmpq    %rdi, %r8
        jl      .Lp2_scal

.Lp2_next:
        addq    $8, %rdx
        leaq    (%rsi,%rdi,8), %rsi       /* next row of A       */
        decq    %r11
        jnz     .Lp2_rows

        /* ---- x = x + z -------------------------------------- */
        movq    24(%rsp), %rdi
        movq    80(%rsp), %rsi            /* x                   */
        movq    96(%rsp), %rdx            /* z                   */
        movq    %rdi, %rax
        shrq    $2, %rax
        xorq    %r8, %r8
        testq   %rax, %rax
        jz      .Lp2z_tail
        .p2align 4
.Lp2z_vec:
        vmovupd (%rsi,%r8,8), %ymm0
        vaddpd  (%rdx,%r8,8), %ymm0, %ymm0
        vmovupd %ymm0, (%rsi,%r8,8)
        addq    $4, %r8
        decq    %rax
        jnz     .Lp2z_vec
.Lp2z_tail:
        cmpq    %rdi, %r8
        jge     .Lp3_begin
.Lp2z_scal:
        vmovsd  (%rsi,%r8,8), %xmm0
        vaddsd  (%rdx,%r8,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi,%r8,8)
        addq    $1, %r8
        cmpq    %rdi, %r8
        jl      .Lp2z_scal

/* =====================================================================
 * 3) w(i) += alpha * sum_j A(i,j)*x(j)
 *
 *    main loop : 16 doubles / iteration (4 YMM vectors, offsets
 *                0, 32, 64, 96 bytes), 4 independent accumulators
 *    tail      : (n & 15) >> 2 chunks of 4 doubles
 *    scalars   : n & 3 elements
 * ===================================================================== */
.Lp3_begin:
        movq    24(%rsp), %rdi            /* n                   */
        movq    32(%rsp), %rsi            /* row pointer into A  */
        movq    80(%rsp), %rdx            /* x base              */
        movq    72(%rsp), %rcx            /* w base              */
        vmovsd   8(%rsp), %xmm7           /* alpha               */
        xorq    %r11, %r11                /* row index i         */

        movq    %rdi, %r9
        andq    $15, %r9                  /* elements left after 16-blocks (0..15) */
        movq    %r9, %r10
        shrq    $2, %r9                   /* 4-element tail chunks (0..3)          */
        andq    $3, %r10                  /* scalar tail elements  (0..3)          */

        .p2align 4
.Lp3_rows:
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        xorq    %r8, %r8                  /* column index j      */

        movq    %rdi, %rax
        shrq    $4, %rax                  /* n / 16              */
        testq   %rax, %rax
        jz      .Lp3_tail4

        .p2align 4
.Lp3_blk:
        vmovupd (%rsi,%r8,8), %ymm4       /* A(i, j+0..3)        */
        vmovupd (%rdx,%r8,8), %ymm5       /* x(j+0..3)           */
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        vmovupd 32(%rsi,%r8,8), %ymm4     /* A(i, j+4..7)        */
        vmovupd 32(%rdx,%r8,8), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1

        vmovupd 64(%rsi,%r8,8), %ymm4     /* A(i, j+8..11)       */
        vmovupd 64(%rdx,%r8,8), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2

        vmovupd 96(%rsi,%r8,8), %ymm4     /* A(i, j+12..15)      */
        vmovupd 96(%rdx,%r8,8), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3

        addq    $16, %r8                  /* 4 vectors * 4 doubles */
        decq    %rax
        jnz     .Lp3_blk

.Lp3_tail4:
        testq   %r9, %r9
        jz      .Lp3_scal
        movq    %r9, %rax
        .p2align 4
.Lp3_tail4loop:
        vmovupd (%rsi,%r8,8), %ymm4
        vmovupd (%rdx,%r8,8), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $4, %r8
        decq    %rax
        jnz     .Lp3_tail4loop

.Lp3_scal:
        vxorpd  %xmm5, %xmm5, %xmm5       /* scalar accumulator */
        testq   %r10, %r10
        jz      .Lp3_hsum
        movq    %r10, %rax
.Lp3_scalloop:
        vmovsd  (%rsi,%r8,8), %xmm4
        vmovsd  (%rdx,%r8,8), %xmm6
        vmulsd  %xmm6, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm5, %xmm5
        addq    $1, %r8
        decq    %rax
        jnz     .Lp3_scalloop

.Lp3_hsum:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0       /* lane 0 = dot product */
        vaddsd  %xmm5, %xmm0, %xmm0       /* + scalar leftovers   */
        vmulsd  %xmm7, %xmm0, %xmm0       /* * alpha              */
        vaddsd  (%rcx,%r11,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx,%r11,8)

        leaq    (%rsi,%rdi,8), %rsi       /* next row of A        */
        addq    $1, %r11
        cmpq    %rdi, %r11
        jl      .Lp3_rows

/* =====================================================================
 * epilogue
 * ===================================================================== */
        vzeroupper
        addq    $176, %rsp
        ret

        .size   gemver, .-gemver
        .section        .note.GNU-stack,"",@progbits
