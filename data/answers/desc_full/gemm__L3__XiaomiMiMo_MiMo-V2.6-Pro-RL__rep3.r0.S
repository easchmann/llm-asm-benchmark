/* ------------------------------------------------------------------
 * void gemm(long ni, long nj, long nk,
 *           double alpha, double beta,
 *           double *C, const double *A, const double *B);
 *
 *   A : ni x nk     B : nk x nj     C : ni x nj      (row-major, doubles)
 *
 *   C := alpha * A * B + beta * C
 *
 * System V AMD64 ABI:
 *   rdi = ni, rsi = nj, rdx = nk
 *   xmm0 = alpha, xmm1 = beta
 *   rcx = C, r8 = A, r9 = B
 *
 * Algorithm:
 *   1) C = beta * C                      (C is one contiguous ni*nj block)
 *   2) for i = 0..ni-1
 *        for k = 0..nk-1
 *          a = alpha * A[i][k]           (broadcast to all 4 lanes)
 *          for j = 0..nj-1
 *            C[i][j] += a * B[k][j]      (contiguous in B and C -> AVX2)
 *
 * Only SSE2/AVX/AVX2 encodings are used (no FMA, no AVX-512).
 * ------------------------------------------------------------------ */

        .text
        .globl  gemm
        .type   gemm, @function
        .p2align 4
gemm:
        /* callee-saved registers we use as loop invariants */
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rbx              /* rbx = ni                    */
        movq    %rsi, %r12              /* r12 = nj                    */
        movq    %rdx, %r13              /* r13 = nk                    */
        movq    %rcx, %r14              /* r14 = &C[0][0]              */
        movq    %r8,  %r15              /* r15 = &A[0][0]              */
        movq    %r9,  %rbp              /* rbp = &B[0][0]              */

        vmovapd %xmm0, %xmm15           /* xmm15 = alpha               */
        vmovapd %xmm1, %xmm14           /* xmm14 = beta                */

        /* ==================================================================
         * 1)  C := beta * C      (flat loop over ni*nj contiguous doubles)
         * ================================================================== */
        movq    %rbx, %rax
        imulq   %r12, %rax              /* rax = ni*nj                 */
        movq    %r14, %rdi              /* rdi = running C pointer     */
        vbroadcastsd %xmm14, %ymm1      /* ymm1 = beta,beta,beta,beta  */

        .p2align 4
.Lb4:
        cmpq    $4, %rax
        jl      .Lb1
        vmulpd  (%rdi), %ymm1, %ymm2
        vmovupd %ymm2, (%rdi)
        addq    $32, %rdi
        subq    $4, %rax
        jmp     .Lb4

.Lb1:
        testq   %rax, %rax
        jz      .Lbdone
        .p2align 4
.Lb1loop:
        vmulsd  (%rdi), %xmm14, %xmm2
        vmovsd  %xmm2, (%rdi)
        addq    $8, %rdi
        decq    %rax
        jne     .Lb1loop
.Lbdone:

        /* ==================================================================
         * 2)  C += alpha * A * B
         *     register map:
         *       r8  = rows of C left to do
         *       r9  = pointer to first element of the current row of C
         *       r10 = pointer into the current row of A  (A[i][k])
         *       r11 = k counter
         *       rdx = pointer to the current row of B    (B[k][0])
         *       rdi = running pointer into the row of C
         *       rsi = running pointer into the row of B
         *       rax = j counter
         * ================================================================== */
        movq    %rbx, %r8               /* rows left                   */
        movq    %r14, %r9               /* C row start                 */
        movq    %r15, %r10              /* A row pointer               */

        .p2align 4
.Lrow:
        movq    %r13, %r11              /* k = nk                       */
        movq    %rbp, %rdx              /* B row = first row of B       */

        .p2align 4
.Lk:
        /* a = alpha * A[i][k], broadcast to 4 lanes */
        vmovsd  (%r10), %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vbroadcastsd %xmm0, %ymm0

        movq    %r9, %rdi               /* restart C row                */
        movq    %rdx, %rsi              /* restart B row                */
        movq    %r12, %rax              /* j = nj                       */

        /* ---- 8 doubles (2 x ymm) per chunk ---- */
        .p2align 4
.Lv8:
        cmpq    $8, %rax
        jl      .Lv4
        vmovupd (%rsi), %ymm1
        vmovupd 32(%rsi), %ymm3
        vmulpd  %ymm0, %ymm1, %ymm1
        vmulpd  %ymm0, %ymm3, %ymm3
        vaddpd  (%rdi), %ymm1, %ymm2
        vaddpd  32(%rdi), %ymm3, %ymm4
        vmovupd %ymm2, (%rdi)
        vmovupd %ymm4, 32(%rdi)
        addq    $64, %rdi
        addq    $64, %rsi
        subq    $8, %rax
        jmp     .Lv8

        /* ---- 4 doubles (1 ymm) per chunk ---- */
.Lv4:
        cmpq    $4, %rax
        jl      .Ls
        vmovupd (%rsi), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  (%rdi), %ymm1, %ymm2
        vmovupd %ymm2, (%rdi)
        addq    $32, %rdi
        addq    $32, %rsi
        subq    $4, %rax
        jmp     .Lv4

        /* ---- scalar tail ---- */
.Ls:
        testq   %rax, %rax
        jz      .Lknext
        .p2align 4
.Lsloop:
        vmovsd  (%rsi), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1     /* xmm0 low lane = a           */
        vaddsd  (%rdi), %xmm1, %xmm2
        vmovsd  %xmm2, (%rdi)
        addq    $8, %rdi
        addq    $8, %rsi
        decq    %rax
        jne     .Lsloop

.Lknext:
        addq    $8, %r10                /* A row pointer -> A[i][k+1]   */
        leaq    (%rdx,%r12,8), %rdx     /* next row of B                */
        decq    %r11
        jne     .Lk

        leaq    (%r9,%r12,8), %r9       /* next row of C                */
        decq    %r8
        jne     .Lrow

        /* done */
        vzeroupper

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   gemm, .-gemm

        .section .note.GNU-stack,"",@progbits
