/*
 * gemm.S -- double precision general matrix multiply
 *
 *   void gemm(long ni, long nj, long nk,
 *             double alpha, double beta,
 *             double *C, const double *A, const double *B);
 *
 *   A : ni x nk, B : nk x nj, C : ni x nj   (row major, no overlap)
 *   Computes   C := alpha * A * B + beta * C.
 *
 * System V AMD64 arguments:
 *   rdi = ni   rsi = nj   rdx = nk   xmm0 = alpha   xmm1 = beta
 *   rcx = C    r8 = A     r9 = B
 *
 * Implementation
 *   1) C := beta * C                      (AVX, 4 doubles per step)
 *   2) tiles of 16 columns combined with k-blocks of (at most) 64 rows;
 *      for every row i four AVX accumulators collect
 *          sum_k A[i][k] * B[k][j..j+15]
 *      The block result is scaled by alpha and added to C at the end of
 *      the k block, so B's tile stays in L1 while it is reused by all i.
 *   3) the 0..15 leftover columns are updated four at a time with AVX
 *      (and the final 1..3 columns with SSE scalar code).
 *
 * Only SSE2 / AVX / AVX2 instructions are used (no FMA, no AVX-512),
 * and no function is ever called.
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

        movq    %rdi, %r12              /* r12 = ni                    */
        movq    %rsi, %r13              /* r13 = nj (byte stride later)*/
        movq    %rdx, %r14              /* r14 = nk                    */
        movq    %rcx, %r15              /* r15 = C                     */
        movq    %r8,  %rbx              /* rbx = A                     */
        movq    %r9,  %rbp              /* rbp = B                     */

        subq    $16, %rsp               /* scratch slot at (%rsp)      */
        vmovsd  %xmm0, (%rsp)
        vmovsd  %xmm1, 8(%rsp)
        vbroadcastsd  (%rsp), %ymm15    /* ymm15 = alpha               */
        vbroadcastsd 8(%rsp), %ymm14    /* ymm14 = beta                */

        /*----------------------------------------------------------
         * 1)  C := beta * C
         *----------------------------------------------------------*/
        movq    %r12, %rax
        imulq   %r13, %rax              /* number of elements of C     */
        movq    %r15, %rcx
.Lbeta4:
        cmpq    $4, %rax
        jb      .Lbeta1
        vmovupd (%rcx), %ymm0
        vmulpd  %ymm14, %ymm0, %ymm0
        vmovupd %ymm0, (%rcx)
        addq    $32, %rcx
        subq    $4, %rax
        jmp     .Lbeta4
.Lbeta1:
        testq   %rax, %rax
        jz      .LbetaEnd
        vmovsd  (%rcx), %xmm0
        vmulsd  %xmm14, %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx)
        addq    $8, %rcx
        decq    %rax
        jmp     .Lbeta1
.LbetaEnd:

        shlq    $3, %r13                /* r13 = nj8 = nj * 8 (stride) */

        /*----------------------------------------------------------
         * 2)  16 column tiles  x  64 row (k) tiles
         *----------------------------------------------------------*/
        xorq    %r10, %r10              /* j0 = 0 (byte offset)        */
.LblockJ:
        movq    %r13, %r11
        andq    $-128, %r11             /* jfin = 16*(nj/16) columns   */
        cmpq    %r11, %r10
        jae     .Ltail                  /* leftover columns -> step 3  */

        leaq    (%rbp,%r10), %r8        /* r8 = &B[0][j0]              */
        xorq    %r9, %r9                /* k0 = 0                      */
.LblockK:
        cmpq    %r14, %r9
        jae     .LnextJ

        movq    %r14, %r11              /* klen = min(64, nk - k0)     */
        subq    %r9, %r11
        movq    $64, %rax
        cmpq    %rax, %r11
        cmova   %rax, %r11

        xorq    %rsi, %rsi              /* i = 0                       */
.Lrow:
        movq    %rsi, %rax              /* aP = &A[i][k0]              */
        imulq   %r14, %rax
        addq    %r9, %rax
        leaq    (%rbx,%rax,8), %rax
        movq    %r8, %rdx               /* bP = &B[k0][j0]             */
        movq    %r11, %rcx              /* countdown = klen            */

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
.Lk:
        vbroadcastsd (%rax), %ymm8      /* a = A[i][k]                 */
        vmovupd (%rdx),   %ymm4
        vmovupd 32(%rdx), %ymm5
        vmovupd 64(%rdx), %ymm6
        vmovupd 96(%rdx), %ymm7
        vmulpd  %ymm8, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmulpd  %ymm8, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        vmulpd  %ymm8, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2
        vmulpd  %ymm8, %ymm7, %ymm7
        vaddpd  %ymm7, %ymm3, %ymm3
        addq    $8, %rax
        addq    %r13, %rdx              /* next row of B               */
        decq    %rcx
        jnz     .Lk

        /* C[i][j0..j0+15] += alpha * acc                            */
        movq    %rsi, %rdx
        imulq   %r13, %rdx
        addq    %r15, %rdx
        addq    %r10, %rdx              /* &C[i][j0]                   */
        vmulpd  %ymm15, %ymm0, %ymm0
        vaddpd  (%rdx), %ymm0, %ymm0
        vmovupd %ymm0, (%rdx)
        vmulpd  %ymm15, %ymm1, %ymm1
        vaddpd  32(%rdx), %ymm1, %ymm1
        vmovupd %ymm1, 32(%rdx)
        vmulpd  %ymm15, %ymm2, %ymm2
        vaddpd  64(%rdx), %ymm2, %ymm2
        vmovupd %ymm2, 64(%rdx)
        vmulpd  %ymm15, %ymm3, %ymm3
        vaddpd  96(%rdx), %ymm3, %ymm3
        vmovupd %ymm3, 96(%rdx)

        incq    %rsi
        cmpq    %r12, %rsi
        jb      .Lrow

        addq    %r11, %r9               /* k0 += klen                  */
        imulq   %r13, %r11              /* klen * nj8                  */
        addq    %r11, %r8               /* r8 = &B[k0][j0] for new k0  */
        jmp     .LblockK
.LnextJ:
        addq    $128, %r10              /* 16 columns = 128 bytes      */
        jmp     .LblockJ

        /*----------------------------------------------------------
         * 3)  0..15 leftover columns
         *----------------------------------------------------------*/
.Ltail:
        movq    %r13, %r9
        andq    $-128, %r9              /* jt = first uncovered column */
        movq    %r13, %rax
        subq    %r9, %rax               /* w  = width (bytes)          */
        jz      .Lret

        movq    %rax, %r10
        andq    $-32, %r10              /* bytes in 4-column chunks    */

        xorq    %rsi, %rsi              /* i = 0                       */
.LtailI:
        movq    %rsi, %r8
        imulq   %r14, %r8
        leaq    (%rbx,%r8,8), %r11      /* &A[i][0]                    */
        movq    %rsi, %r8
        imulq   %r13, %r8
        addq    %r15, %r8
        addq    %r9, %r8                /* &C[i][jt]                   */
        movq    %rbp, %rdx
        addq    %r9, %rdx               /* &B[0][jt]                   */
        xorq    %rdi, %rdi              /* k = 0                       */
.LtailK:
        cmpq    %r14, %rdi
        jae     .LnextTailI

        vmovsd  (%r11), %xmm2           /* A[i][k]                     */
        vmulsd  %xmm15, %xmm2, %xmm2    /* alpha * A[i][k]             */
        vmovsd  %xmm2, (%rsp)
        vbroadcastsd (%rsp), %ymm8
        addq    $8, %r11

        xorq    %rcx, %rcx              /* byte offset inside the row  */
.LtailVec:
        cmpq    %r10, %rcx
        jae     .LtailRem
        vmovupd (%rdx,%rcx), %ymm4
        vmulpd  %ymm8, %ymm4, %ymm4
        vmovupd (%r8,%rcx), %ymm0
        vaddpd  %ymm4, %ymm0, %ymm0
        vmovupd %ymm0, (%r8,%rcx)
        addq    $32, %rcx
        jmp     .LtailVec
.LtailRem:
        cmpq    %rax, %rcx
        jae     .LnextTailK
        vmovsd  (%rdx,%rcx), %xmm3
        vmulsd  %xmm8, %xmm3, %xmm3
        vaddsd  (%r8,%rcx), %xmm3, %xmm3
        vmovsd  %xmm3, (%r8,%rcx)
        addq    $8, %rcx
        jmp     .LtailRem
.LnextTailK:
        addq    %r13, %rdx              /* next row of B               */
        incq    %rdi
        jmp     .LtailK
.LnextTailI:
        incq    %rsi
        cmpq    %r12, %rsi
        jb      .LtailI

.Lret:
        vzeroupper
        addq    $16, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   gemm, .-gemm

        .section .note.GNU-stack,"",@progbits
