/*
 * gemm  --  C = beta*C + alpha*A*B   (double precision, row major)
 *
 * void gemm(long ni, long nj, long nk,
 *           double alpha, double beta,
 *           double *C, const double *A, const double *B);
 *
 * System V AMD64 ABI:
 *     rdi = ni , rsi = nj , rdx = nk
 *     xmm0 = alpha , xmm1 = beta
 *     rcx = C , r8 = A , r9 = B
 *
 * A is ni x nk, B is nk x nj, C is ni x nj and element (i,j) of a matrix
 * with cj columns is at offset 8*(i*cj + j).
 *
 * Idea: for every block of one output row the block is loaded once
 * (scaled by beta) into ymm/xmm registers, the whole k loop accumulates
 * into these registers and the result is stored back once.  Blocks of
 * 16, 4, 2 and 1 doubles cover every possible value of nj.
 *
 * Per output element exactly the same operations are performed and in
 * the same order as the reference code:
 *     c = c*beta;  for (k) c += (alpha*A[i][k]) * B[k][j];
 * (no FMA is used, so no changed rounding).
 *
 * Only SSE3/AVX instructions are used (no AVX-2/AVX-512, no calls).
 */

        .text
        .globl  gemm
        .type   gemm, @function
        .p2align 4
gemm:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $32, %rsp

        /* alpha -> ymm8 , beta -> ymm9 (broadcast via memory: plain AVX) */
        vmovsd  %xmm0, (%rsp)                /* alpha */
        vmovsd  %xmm1, 8(%rsp)               /* beta  */
        vbroadcastsd (%rsp),  %ymm8          /* alpha in all lanes */
        vbroadcastsd 8(%rsp), %ymm9          /* beta  in all lanes */

        movq    %rdi, %r15                   /* ni  */
        movq    %rsi, %rbx                   /* nj  */
        movq    %rdx, %r12                   /* nk  */
        movq    %rcx, %r13                   /* &C[i][0] (walking) */
        movq    %r8,  %r14                   /* &A[i][0] (walking) */
        /* %r9 = base of B, stays unchanged */

        .p2align 4
.Lrow:                                       /* one pass per row of C */
        xorq    %rcx, %rcx                   /* byte offset of the j block */

        /* ================= blocks of 16 doubles ================= */
        movq    %rbx, %rax
        shrq    $4, %rax                     /* nj / 16  */
        testq   %rax, %rax
        jz      .Lno16

        .p2align 4
.Lblk16:
        leaq    (%r13,%rcx), %rdi            /* &C[i][j]  */
        leaq    (%r9,%rcx),  %rsi            /* &B[0][j]  */

        vmovupd     0(%rdi), %ymm0           /* acc = beta * C */
        vmovupd    32(%rdi), %ymm1
        vmovupd    64(%rdi), %ymm2
        vmovupd    96(%rdi), %ymm3
        vmulpd  %ymm9, %ymm0, %ymm0
        vmulpd  %ymm9, %ymm1, %ymm1
        vmulpd  %ymm9, %ymm2, %ymm2
        vmulpd  %ymm9, %ymm3, %ymm3

        xorq    %r10, %r10                   /* k */
        .p2align 4
.Lk16:
        vbroadcastsd (%r14,%r10,8), %ymm10   /* A[i][k]           */
        vmulpd      %ymm8,   %ymm10, %ymm10  /* alpha * A[i][k]   */

        vmovupd     0(%rsi), %ymm4
        vmovupd    32(%rsi), %ymm5
        vmovupd    64(%rsi), %ymm6
        vmovupd    96(%rsi), %ymm7

        vmulpd  %ymm10, %ymm4, %ymm4
        vmulpd  %ymm10, %ymm5, %ymm5
        vmulpd  %ymm10, %ymm6, %ymm6
        vmulpd  %ymm10, %ymm7, %ymm7

        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3

        leaq    (%rsi,%rbx,8), %rsi          /* next row of B    */
        incq    %r10
        cmpq    %r12, %r10
        jb      .Lk16

        vmovupd %ymm0,  0(%rdi)
        vmovupd %ymm1, 32(%rdi)
        vmovupd %ymm2, 64(%rdi)
        vmovupd %ymm3, 96(%rdi)

        addq    $128, %rcx
        decq    %rax
        jnz     .Lblk16
.Lno16:

        /* ================= blocks of 4 doubles ================== */
        movq    %rbx, %rax
        shlq    $3, %rax                     /* 8*nj             */
        subq    %rcx, %rax                   /* bytes left       */

        movq    %rax, %r11
        shrq    $5, %r11                     /* /32 -> # of blocks */
        testq   %r11, %r11
        jz      .Lno4

        .p2align 4
.Lblk4:
        leaq    (%r13,%rcx), %rdi
        leaq    (%r9,%rcx),  %rsi

        vmovupd (%rdi), %ymm0
        vmulpd  %ymm9, %ymm0, %ymm0          /* acc = beta * C   */

        xorq    %r10, %r10
        .p2align 4
.Lk4:
        vbroadcastsd (%r14,%r10,8), %ymm10
        vmulpd      %ymm8,   %ymm10, %ymm10
        vmovupd     (%rsi),  %ymm4
        vmulpd      %ymm10,  %ymm4,  %ymm4
        vaddpd      %ymm4,   %ymm0,  %ymm0
        leaq    (%rsi,%rbx,8), %rsi
        incq    %r10
        cmpq    %r12, %r10
        jb      .Lk4

        vmovupd %ymm0, (%rdi)

        addq    $32, %rcx
        decq    %r11
        jnz     .Lblk4
.Lno4:

        /* ================= blocks of 2 doubles ================== */
        movq    %rbx, %rax
        shlq    $3, %rax
        subq    %rcx, %rax                   /* 0, 8, 16 or 24 bytes */

        .p2align 4
.Lblk2:
        cmpq    $16, %rax
        jb      .Lsingle

        leaq    (%r13,%rcx), %rdi
        leaq    (%r9,%rcx),  %rsi

        vmovupd (%rdi), %xmm0
        vmulpd  %xmm9, %xmm0, %xmm0

        xorq    %r10, %r10
        .p2align 4
.Lk2:
        vmovddup (%r14,%r10,8), %xmm10       /* A[i][k] in both lanes */
        vmulpd   %xmm8,  %xmm10, %xmm10
        vmovupd  (%rsi), %xmm4
        vmulpd   %xmm10, %xmm4,  %xmm4
        vaddpd   %xmm4,  %xmm0,  %xmm0
        leaq    (%rsi,%rbx,8), %rsi
        incq    %r10
        cmpq    %r12, %r10
        jb      .Lk2

        vmovupd %xmm0, (%rdi)

        addq    $16, %rcx
        subq    $16, %rax
        jmp     .Lblk2

        /* ================= final element ======================= */
        .p2align 4
.Lsingle:
        testq   %rax, %rax
        jz      .Lrowdone

        leaq    (%r13,%rcx), %rdi
        leaq    (%r9,%rcx),  %rsi

        vmovsd  (%rdi), %xmm0
        vmulsd  %xmm9,  %xmm0, %xmm0         /* c *= beta        */

        movq    %rsi, %r11
        xorq    %r10, %r10
        .p2align 4
.Lk1:
        vmovsd  (%r14,%r10,8), %xmm4
        vmulsd  %xmm8,  %xmm4, %xmm4
        vmulsd  (%r11), %xmm4, %xmm4
        vaddsd  %xmm4,  %xmm0, %xmm0
        leaq    (%r11,%rbx,8), %r11
        incq    %r10
        cmpq    %r12, %r10
        jb      .Lk1

        vmovsd  %xmm0, (%rdi)

.Lrowdone:
        leaq    (%r13,%rbx,8), %r13          /* next row of C   */
        leaq    (%r14,%r12,8), %r14          /* next row of A   */
        decq    %r15
        jnz     .Lrow

        addq    $32, %rsp
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   gemm, .-gemm

        .section .note.GNU-stack,"",@progbits
