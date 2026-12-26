/* mm2.S
 *
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B, const double *C,
 *          double *D);
 *
 *  Row major storage:  A: ni x nk,  B: nk x nj,  C: nj x nl,
 *                      D: ni x nl,  tmp: ni x nj
 *
 *      tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
 *      D[i][l]   = beta  * D[i][l] + sum_j tmp[i][j] * C[j][l]
 *
 *  x86-64, System V ABI, GNU assembler, AT&T syntax.
 *  Uses SSE2/AVX only (no AVX2-only opcodes, no FMA, no AVX-512), unaligned
 *  memory accesses everywhere, exact tail handling (no access past the end
 *  of an array), and no calls to any other function.
 */

        .text

/* ====================================================================
 *  ROW_AXPY :  dst[i] = dst[i] + s * src[i]   for i = 0 .. n-1
 *      in : %rax = dst, %rbx = src, %rcx = n,
 *           %ymm8 = s replicated in all four double lanes
 *      out: memory updated
 *      clobbers %rax,%rbx,%rcx,%ymm0-%ymm3,%ymm8 low lanes
 * ==================================================================== */
        .macro  ROW_AXPY
        cmpq    $8, %rcx
        jb      1f
2:
        vmovupd (%rax), %ymm0
        vmovupd (%rbx), %ymm1
        vmulpd  %ymm8, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rax)

        vmovupd 32(%rax), %ymm2
        vmovupd 32(%rbx), %ymm3
        vmulpd  %ymm8, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        vmovupd %ymm2, 32(%rax)

        addq    $64, %rax
        addq    $64, %rbx
        subq    $8, %rcx
        cmpq    $8, %rcx
        jae     2b
1:
        cmpq    $4, %rcx
        jb      3f
        vmovupd (%rax), %ymm0
        vmovupd (%rbx), %ymm1
        vmulpd  %ymm8, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rax)
        addq    $32, %rax
        addq    $32, %rbx
        subq    $4, %rcx
3:
        cmpq    $2, %rcx
        jb      4f
        vmovupd (%rax), %xmm0
        vmovupd (%rbx), %xmm1
        vmulpd  %xmm8, %xmm1, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vmovupd %xmm0, (%rax)
        addq    $16, %rax
        addq    $16, %rbx
        subq    $2, %rcx
4:
        testq   %rcx, %rcx
        jz      5f
        vmovsd  (%rax), %xmm0
        vmovsd  (%rbx), %xmm1
        vmulsd  %xmm8, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rax)
5:
        .endm

/* ====================================================================
 *  ROW_SCAL :  dst[i] = s * dst[i]   for i = 0 .. n-1
 *      in : %rax = dst, %rcx = n, %ymm8 = s replicated in 4 lanes
 *      clobbers %rax,%rcx,%ymm0,%ymm1
 * ==================================================================== */
        .macro  ROW_SCAL
        cmpq    $8, %rcx
        jb      1f
2:
        vmovupd (%rax), %ymm0
        vmulpd  %ymm8, %ymm0, %ymm0
        vmovupd %ymm0, (%rax)
        vmovupd 32(%rax), %ymm1
        vmulpd  %ymm8, %ymm1, %ymm1
        vmovupd %ymm1, 32(%rax)
        addq    $64, %rax
        subq    $8, %rcx
        cmpq    $8, %rcx
        jae     2b
1:
        cmpq    $4, %rcx
        jb      3f
        vmovupd (%rax), %ymm0
        vmulpd  %ymm8, %ymm0, %ymm0
        vmovupd %ymm0, (%rax)
        addq    $32, %rax
        subq    $4, %rcx
3:
        cmpq    $2, %rcx
        jb      4f
        vmovupd (%rax), %xmm0
        vmulpd  %xmm8, %xmm0, %xmm0
        vmovupd %xmm0, (%rax)
        addq    $16, %rax
        subq    $2, %rcx
4:
        testq   %rcx, %rcx
        jz      5f
        vmovsd  (%rax), %xmm0
        vmulsd  %xmm8, %xmm0, %xmm0
        vmovsd  %xmm0, (%rax)
5:
        .endm

/* ==================================================================== */

        .p2align 4
        .globl  mm2
        .type   mm2, @function
mm2:
        /* ---- pick up the stack parameters before pushing anything ---- */
        movq    8(%rsp),  %r10          /* B */
        movq    16(%rsp), %r11          /* C */
        movq    24(%rsp), %rax          /* D */

        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $104, %rsp

        /* ---- spill everything ---- */
        movq    %rdi,  0(%rsp)          /* ni   */
        movq    %rsi,  8(%rsp)          /* nj   */
        movq    %rdx, 16(%rsp)          /* nk   */
        movq    %rcx, 24(%rsp)          /* nl   */
        movsd   %xmm0, 32(%rsp)         /* alpha */
        movsd   %xmm1, 40(%rsp)         /* beta  */
        movq    %r8,  48(%rsp)          /* tmp  */
        movq    %r9,  56(%rsp)          /* A    */
        movq    %r10, 64(%rsp)          /* B    */
        movq    %r11, 72(%rsp)          /* C    */
        movq    %rax, 80(%rsp)          /* D    */

        /* ================================================================
         *  tmp = 0            (ni*nj contiguous doubles)
         * ================================================================ */
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    48(%rsp), %rax          /* dst = tmp              */
        movq    0(%rsp), %rcx
        imulq   8(%rsp), %rcx           /* count = ni * nj        */
.L_zero:
        cmpq    $8, %rcx
        jb      .L_zero_tail
        vmovupd %ymm0, (%rax)
        vmovupd %ymm0, 32(%rax)
        addq    $64, %rax
        subq    $8, %rcx
        jmp     .L_zero
.L_zero_tail:
        cmpq    $4, %rcx
        jb      .L_z2
        vmovupd %ymm0, (%rax)
        addq    $32, %rax
        subq    $4, %rcx
.L_z2:
        cmpq    $2, %rcx
        jb      .L_z1
        vmovupd %xmm0, (%rax)
        addq    $16, %rax
        subq    $2, %rcx
.L_z1:
        testq   %rcx, %rcx
        jz      .L_zdone
        vmovsd  %xmm0, (%rax)
.L_zdone:

        /* ================================================================
         *  tmp += alpha * A * B          (rank-1 updates over k)
         *
         *  for i = 0..ni-1:
         *      for k = 0..nk-1:
         *          s = alpha * A[i][k]
         *          tmp[i][j] += s * B[k][j]     for all j
         * ================================================================ */
        movq    8(%rsp), %rsi           /* nj                   */
        movq    %rsi, %r12
        shlq    $3, %r12                /* r12 = nj*8  (B / tmp row stride) */
        movq    16(%rsp), %r14
        shlq    $3, %r14                /* r14 = nk*8  (A row stride)       */
        movq    56(%rsp), %r13          /* pA = A                            */
        movq    48(%rsp), %r11          /* pT = tmp                          */
        movq    0(%rsp), %rdx           /* i = ni                            */

.L_i1:
        movq    64(%rsp), %r9           /* pB  = B                */
        movq    %r13, %r15              /* pAk = pA               */
        movq    16(%rsp), %rdi          /* k = nk                 */
.L_k1:
        vmovsd  32(%rsp), %xmm0         /* alpha                  */
        vmulsd  (%r15), %xmm0, %xmm0    /* s = alpha * A[i][k]    */
        vmovsd  %xmm0, 88(%rsp)
        vbroadcastsd 88(%rsp), %ymm8

        movq    %r11, %rax              /* dst = tmp row i        */
        movq    %r9,  %rbx              /* src = B row k          */
        movq    %rsi, %rcx              /* n = nj                 */
        ROW_AXPY

        addq    $8,  %r15               /* pAk += 8               */
        addq    %r12, %r9               /* pB  += nj*8            */
        decq    %rdi
        jnz     .L_k1

        addq    %r14, %r13              /* pA += nk*8             */
        addq    %r12, %r11              /* pT += nj*8             */
        decq    %rdx
        jnz     .L_i1

        /* ================================================================
         *  D = beta * D + tmp * C
         *
         *  for i = 0..ni-1:
         *      D[i][l] *= beta                                  (all l)
         *      for j = 0..nj-1:
         *          s = tmp[i][j]
         *          D[i][l] += s * C[j][l]                       (all l)
         * ================================================================ */
        movq    24(%rsp), %rsi          /* nl                   */
        movq    %rsi, %r12
        shlq    $3, %r12                /* r12 = nl*8  (C / D row stride) */
        movq    8(%rsp), %r10           /* nj                   */
        movq    %r10, %rbp
        shlq    $3, %rbp                /* rbp = nj*8  (tmp row stride)   */
        movq    80(%rsp), %r15          /* pD = D                */
        movq    48(%rsp), %r14          /* pT = tmp              */
        movq    0(%rsp), %rdx           /* i = ni                */

.L_i2:
        /* D row i *= beta */
        vmovsd  40(%rsp), %xmm0         /* beta                 */
        vmovsd  %xmm0, 88(%rsp)
        vbroadcastsd 88(%rsp), %ymm8
        movq    %r15, %rax              /* dst = D row i        */
        movq    %rsi, %rcx              /* n = nl               */
        ROW_SCAL

        /* D row i += sum_j tmp[i][j] * C row j */
        movq    72(%rsp), %r11          /* pC  = C              */
        movq    %r14, %r13              /* pTj = pT             */
        movq    %r10, %rdi              /* j = nj               */
.L_j2:
        vmovsd  (%r13), %xmm0           /* s = tmp[i][j]        */
        vmovsd  %xmm0, 88(%rsp)
        vbroadcastsd 88(%rsp), %ymm8
        movq    %r15, %rax              /* dst = D row i        */
        movq    %r11, %rbx              /* src = C row j        */
        movq    %rsi, %rcx              /* n = nl               */
        ROW_AXPY

        addq    $8,  %r13               /* pTj += 8             */
        addq    %r12, %r11              /* pC  += nl*8          */
        decq    %rdi
        jnz     .L_j2

        addq    %r12, %r15              /* pD += nl*8           */
        addq    %rbp, %r14              /* pT += nj*8           */
        decq    %rdx
        jnz     .L_i2

        /* ---- epilogue ---- */
        vzeroupper
        addq    $104, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   mm2, .-mm2
