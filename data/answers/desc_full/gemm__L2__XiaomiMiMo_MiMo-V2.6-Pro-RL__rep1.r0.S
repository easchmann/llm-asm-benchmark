/*
 * gemm: C = alpha * A * B + beta * C
 *
 *   A : ni x nk   (row-major)
 *   B : nk x nj   (row-major)
 *   C : ni x nj   (row-major, input/output)
 *
 * System V AMD64 ABI:
 *   rdi = ni, rsi = nj, rdx = nk
 *   xmm0 = alpha, xmm1 = beta
 *   rcx = C, r8 = A, r9 = B
 *
 * Algorithm:
 *   1) C <- beta * C                (vectorised, 4 doubles / ymm)
 *   2) for i, for k:  a = alpha*A[i][k];  C[i][0:nj] += a * B[k][0:nj]
 *      (inner j loop vectorised over j, scalar tail for nj % 4)
 *
 * Summation order over k is increasing, so results match the naive
 * reference implementation's rounding.
 *
 * Uses AVX/AVX2 only (no AVX-512, no FMA), calls no other function.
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
        subq    $32, %rsp               /* stack: 0=alpha 8=beta 16=nj*8 */

        vmovsd  %xmm0, 0(%rsp)          /* alpha                          */
        vmovsd  %xmm1, 8(%rsp)          /* beta                           */
        movq    %rdi, %r12              /* ni                             */
        movq    %rsi, %r13              /* nj                             */
        movq    %rdx, %r14              /* nk                             */
        /* rcx = C, r8 = A, r9 = B are preserved for the whole function  */

        leaq    (,%r13,8), %rax         /* nj * sizeof(double)            */
        movq    %rax, 16(%rsp)

        /* ---------------- C = beta * C ------------------------------- */
        movq    %r12, %rax
        imulq   %r13, %rax              /* total = ni * nj                */
        vbroadcastsd 8(%rsp), %ymm2     /* beta broadcast                 */
        movq    %rcx, %rdi              /* destination pointer            */
        movq    %rax, %rdx              /* remaining elements             */
        cmpq    $4, %rdx
        jb      .Lscale_tail
        .p2align 4
.Lscale_vec:
        vmovupd (%rdi), %ymm0
        vmulpd  %ymm2, %ymm0, %ymm0
        vmovupd %ymm0, (%rdi)
        addq    $32, %rdi
        subq    $4, %rdx
        cmpq    $4, %rdx
        jae     .Lscale_vec
.Lscale_tail:
        testq   %rdx, %rdx
        jz      .Lscale_done
.Lscale_scalar:
        vmovsd  (%rdi), %xmm0
        vmulsd  8(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        decq    %rdx
        jnz     .Lscale_scalar
.Lscale_done:

        /* ---------------- C += alpha * A * B ------------------------- */
        movq    %rcx, %r10              /* c_row                          */
        movq    %r8,  %r11              /* a_row                          */
        movq    %r12, %rbx              /* rows left (ni)                 */
        .p2align 4
.Lrow:
        movq    %r9,  %rdi              /* b_row = B  (restart each i)     */
        movq    %r14, %r15              /* k left (nk)                     */
.Lk:
        vmovsd  0(%rsp), %xmm3          /* alpha                          */
        vmulsd  (%r11), %xmm3, %xmm3    /* a = alpha * A[i][k]            */
        vbroadcastsd %xmm3, %ymm1       /* broadcast a over 4 lanes       */
        movq    %r10, %rsi              /* c pointer = c_row              */
        movq    %r13, %rdx              /* j left (nj)                    */
        cmpq    $4, %rdx
        jb      .Ltail
        .p2align 4
.Lj:
        vmovupd (%rdi), %ymm2           /* 4 elements of B[k][j]          */
        vmulpd  %ymm1, %ymm2, %ymm2     /* * a                            */
        vaddpd  (%rsi), %ymm2, %ymm2    /* + C[i][j]                      */
        vmovupd %ymm2, (%rsi)
        addq    $32, %rdi
        addq    $32, %rsi
        subq    $4, %rdx
        cmpq    $4, %rdx
        jae     .Lj
.Ltail:
        testq   %rdx, %rdx
        jz      .Lkdone
.Lscalar:
        vmovsd  (%rdi), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vaddsd  (%rsi), %xmm2, %xmm2
        vmovsd  %xmm2, (%rsi)
        addq    $8, %rdi
        addq    $8, %rsi
        decq    %rdx
        jnz     .Lscalar
.Lkdone:
        addq    $8, %r11                /* next element of A row          */
        decq    %r15
        jnz     .Lk
        addq    16(%rsp), %r10          /* next row of C (r11 already
                                           advanced past the A row)       */
        decq    %rbx
        jnz     .Lrow

        vzeroupper
        addq    $32, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   gemm, .-gemm

        .section .note.GNU-stack,"",@progbits
