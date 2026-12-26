/*
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D);
 *
 *   tmp = alpha * (A * B)          (ni x nk) * (nk x nj)  ->  (ni x nj)
 *   D   = beta  * D + tmp * C      (ni x nj) * (nj x nl)  ->  (ni x nl)
 *
 * All matrices are stored row-major: element (i,j) of a matrix with c
 * columns lives at index i*c + j.  tmp is scratch space (its final content
 * is not checked), no arrays overlap.  Vectorised with AVX/AVX2 (256-bit),
 * tails handled with scalar (VEX) ops -- no AVX-512, no FMA, no calls.
 */

        .text
        .p2align 4
        .globl mm2
        .type mm2, @function
mm2:
        /* alpha -> ymm15 (4 lanes), beta -> ymm14 (4 lanes);
           lane 0 is reused as the scalar value by the tail kernels. */
        vbroadcastsd %xmm0, %ymm15
        vbroadcastsd %xmm1, %ymm14

        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $8, %rsp                /* 16-byte stack alignment */

        movq    %rdi, %r12              /* ni */
        movq    %rsi, %r13              /* nj */
        movq    %rdx, %r14              /* nk */
        movq    %rcx, %r15              /* nl */
        movq    %r8,  %rbp              /* tmp base */
        movq    64(%rsp), %rbx          /* B base   (rest. later) */
        /* 72(%rsp) = C, 80(%rsp) = D ; r9 = A base on entry */

/* ================================================================
   PASS 1 :  tmp = alpha * (A * B)
   ================================================================ */
        movq    %r9, %rsi               /* A row pointer   */
        movq    %rbp, %r8               /* tmp row pointer */
        movq    %r12, %rdi              /* i counter       */

.Lp1_row:
        movq    %rbx, %r9               /* B column cursor at row start */

        /* ---- 16 column blocks ---------------------------------- */
        movq    %r13, %r11
        shrq    $4, %r11                /* n16 = nj >> 4 */
        testq   %r11, %r11
        jz      .Lp1_4_begin

.Lp1_16:
        movq    %rsi, %rdx              /* scan of A[i,k]   */
        movq    %r9,  %r10              /* scan of B[k,j0..] */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        movq    %r14, %rcx              /* k counter */
.Lp1_16_k:
        vbroadcastsd (%rdx), %ymm4
        addq    $8, %rdx
        vmovupd (%r10), %ymm5
        vmovupd 32(%r10), %ymm6
        vmovupd 64(%r10), %ymm7
        vmovupd 96(%r10), %ymm8
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmulpd  %ymm6, %ymm4, %ymm6
        vaddpd  %ymm6, %ymm1, %ymm1
        vmulpd  %ymm7, %ymm4, %ymm7
        vaddpd  %ymm7, %ymm2, %ymm2
        vmulpd  %ymm8, %ymm4, %ymm8
        vaddpd  %ymm8, %ymm3, %ymm3
        leaq    (%r10, %r13, 8), %r10   /* next row of B (+8*nj) */
        decq    %rcx
        jnz     .Lp1_16_k

        vmulpd  %ymm15, %ymm0, %ymm0    /* scale by alpha */
        vmulpd  %ymm15, %ymm1, %ymm1
        vmulpd  %ymm15, %ymm2, %ymm2
        vmulpd  %ymm15, %ymm3, %ymm3
        vmovupd %ymm0, (%r8)
        vmovupd %ymm1, 32(%r8)
        vmovupd %ymm2, 64(%r8)
        vmovupd %ymm3, 96(%r8)
        addq    $128, %r8
        addq    $128, %r9
        decq    %r11
        jnz     .Lp1_16

        /* ---- 4 column blocks ----------------------------------- */
.Lp1_4_begin:
        movq    %r13, %r11
        andq    $15, %r11
        shrq    $2, %r11                /* n4 = (nj & 15) >> 2 */
        testq   %r11, %r11
        jz      .Lp1_tail_begin

.Lp1_4:
        movq    %rsi, %rdx
        movq    %r9,  %r10
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r14, %rcx
.Lp1_4_k:
        vbroadcastsd (%rdx), %ymm4
        addq    $8, %rdx
        vmovupd (%r10), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        leaq    (%r10, %r13, 8), %r10
        decq    %rcx
        jnz     .Lp1_4_k
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r8)
        addq    $32, %r8
        addq    $32, %r9
        decq    %r11
        jnz     .Lp1_4

        /* ---- 1..3 scalar trailing columns ---------------------- */
.Lp1_tail_begin:
        movq    %r13, %r11
        andq    $3, %r11                /* n1 = nj & 3 */
        jz      .Lp1_row_next

.Lp1_tail:
        vxorpd  %xmm0, %xmm0, %xmm0     /* accumulator */
        movq    %rsi, %rdx              /* A scan      */
        movq    %r9,  %r10              /* B scan      */
        movq    %r14, %rcx              /* k counter   */
.Lp1_tail_k:
        vmovsd  (%rdx), %xmm1
        vmovsd  (%r10), %xmm2
        vmulsd  %xmm2, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    $8, %rdx
        leaq    (%r10, %r13, 8), %r10
        decq    %rcx
        jnz     .Lp1_tail_k
        vmulsd  %xmm15, %xmm0, %xmm0    /* * alpha */
        vmovsd  %xmm0, (%r8)
        addq    $8, %r8
        addq    $8, %r9
        decq    %r11
        jnz     .Lp1_tail

.Lp1_row_next:
        leaq    (%rsi, %r14, 8), %rsi   /* next row of A (+8*nk) */
        decq    %rdi
        jnz     .Lp1_row

/* ================================================================
   PASS 2 :  D = beta * D + tmp * C
   ================================================================ */
        movq    %rbp, %rsi              /* tmp row pointer */
        movq    72(%rsp), %rbx          /* C base          */
        movq    80(%rsp), %r8           /* D row pointer   */
        movq    %r12, %rdi              /* i counter       */

.Lp2_row:
        movq    %rbx, %r9               /* C column cursor at row start */

        /* ---- 16 column blocks ---------------------------------- */
        movq    %r15, %r11
        shrq    $4, %r11                /* n16 = nl >> 4 */
        testq   %r11, %r11
        jz      .Lp2_4_begin

.Lp2_16:
        movq    %rsi, %rdx              /* scan of tmp[i,j] */
        movq    %r9,  %r10              /* scan of C[j,l0..] */
        vmovupd (%r8), %ymm0
        vmovupd 32(%r8), %ymm1
        vmovupd 64(%r8), %ymm2
        vmovupd 96(%r8), %ymm3
        vmulpd  %ymm14, %ymm0, %ymm0    /* beta * D */
        vmulpd  %ymm14, %ymm1, %ymm1
        vmulpd  %ymm14, %ymm2, %ymm2
        vmulpd  %ymm14, %ymm3, %ymm3
        movq    %r13, %rcx              /* j counter */
.Lp2_16_j:
        vbroadcastsd (%rdx), %ymm4
        addq    $8, %rdx
        vmovupd (%r10), %ymm5
        vmovupd 32(%r10), %ymm6
        vmovupd 64(%r10), %ymm7
        vmovupd 96(%r10), %ymm8
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmulpd  %ymm6, %ymm4, %ymm6
        vaddpd  %ymm6, %ymm1, %ymm1
        vmulpd  %ymm7, %ymm4, %ymm7
        vaddpd  %ymm7, %ymm2, %ymm2
        vmulpd  %ymm8, %ymm4, %ymm8
        vaddpd  %ymm8, %ymm3, %ymm3
        leaq    (%r10, %r15, 8), %r10   /* next row of C (+8*nl) */
        decq    %rcx
        jnz     .Lp2_16_j
        vmovupd %ymm0, (%r8)
        vmovupd %ymm1, 32(%r8)
        vmovupd %ymm2, 64(%r8)
        vmovupd %ymm3, 96(%r8)
        addq    $128, %r8
        addq    $128, %r9
        decq    %r11
        jnz     .Lp2_16

        /* ---- 4 column blocks ----------------------------------- */
.Lp2_4_begin:
        movq    %r15, %r11
        andq    $15, %r11
        shrq    $2, %r11                /* n4 = (nl & 15) >> 2 */
        testq   %r11, %r11
        jz      .Lp2_tail_begin

.Lp2_4:
        movq    %rsi, %rdx
        movq    %r9,  %r10
        vmovupd (%r8), %ymm0
        vmulpd  %ymm14, %ymm0, %ymm0
        movq    %r13, %rcx
.Lp2_4_j:
        vbroadcastsd (%rdx), %ymm4
        addq    $8, %rdx
        vmovupd (%r10), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        leaq    (%r10, %r15, 8), %r10
        decq    %rcx
        jnz     .Lp2_4_j
        vmovupd %ymm0, (%r8)
        addq    $32, %r8
        addq    $32, %r9
        decq    %r11
        jnz     .Lp2_4

        /* ---- 1..3 scalar trailing columns ---------------------- */
.Lp2_tail_begin:
        movq    %r15, %r11
        andq    $3, %r11                /* n1 = nl & 3 */
        jz      .Lp2_row_next

.Lp2_tail:
        vmovsd  (%r8), %xmm0
        vmulsd  %xmm14, %xmm0, %xmm0    /* beta * D[i,col] */
        movq    %rsi, %rdx
        movq    %r9,  %r10
        movq    %r13, %rcx              /* j counter */
.Lp2_tail_j:
        vmovsd  (%rdx), %xmm2           /* tmp[i,j] */
        vmovsd  (%r10), %xmm3           /* C[j,col] */
        vmulsd  %xmm2, %xmm3, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    $8, %rdx
        leaq    (%r10, %r15, 8), %r10
        decq    %rcx
        jnz     .Lp2_tail_j
        vmovsd  %xmm0, (%r8)
        addq    $8, %r8
        addq    $8, %r9
        decq    %r11
        jnz     .Lp2_tail

.Lp2_row_next:
        leaq    (%rsi, %r13, 8), %rsi   /* next row of tmp (+8*nj) */
        decq    %rdi
        jnz     .Lp2_row

        /* ---------------- epilogue ---------------- */
        vzeroupper
        addq    $8, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
