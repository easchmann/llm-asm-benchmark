/*
 * trmm:
 *      B <- alpha * A' * B
 *
 *   A : m x m, row-major, unit lower triangular
 *       A[i][i] := 1 (implicit), A[k][i] used for k > i, upper part ignored.
 *   B : m x n, row-major, overwritten with the result.
 *
 * System V ABI:  rdi = m, rsi = n, xmm0 = alpha, rcx = A, r8 = B
 *
 * Algorithm (everything is done in place on B):
 *   C[i][j] = alpha * ( B[i][j] + sum_{k>i} A[k][i] * B[k][j] )
 *
 *   1) scale the whole of B by alpha (B is contiguous, m*n doubles);
 *   2) for k = 1 .. m-1:
 *          for i = 0 .. k-1:
 *              B[i,:] += A[k][i] * B[k,:]
 *      Row k is only ever used as a *source* at the moment the outer loop
 *      reaches k (rows are overwritten only as targets, i.e. at outer
 *      indices k' > k), so the source values are still the alpha-scaled
 *      originals.  Afterwards
 *          B[i] = alpha * B[i] + alpha * sum_{k>i} A[k][i]*B[k] ,
 *      i.e. exactly alpha * A' * B.
 *
 * The inner "axpy" runs over the row and is vectorised with AVX
 * (4 doubles/ymm, 8 doubles/iteration) plus a scalar tail.
 *
 * No external calls, no AVX-512.
 */

        .text
        .globl  trmm
        .type   trmm, @function
        .p2align 4
trmm:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              /* r12 = m                */
        movq    %rsi, %r13              /* r13 = n                */
        movq    %rcx, %r14              /* r14 = A                */
        movq    %r8,  %r15              /* r15 = B                */
        movq    %r13, %r10
        shlq    $3, %r10                /* r10 = 8*n  (row stride) */

        /* ---------- 1) B <- alpha * B ---------- */
        movq    %r12, %rax
        imulq   %r13, %rax              /* rax = m*n              */
        vbroadcastsd %xmm0, %ymm8       /* ymm8 = alpha           */
        movq    %rax, %rcx
        movq    %r15, %rdx
        cmpq    $8, %rcx
        jb      .Lsc_small
.Lsc_vec:
        vmulpd    (%rdx), %ymm8, %ymm0
        vmulpd  32(%rdx), %ymm8, %ymm1
        vmovupd %ymm0,    (%rdx)
        vmovupd %ymm1,  32(%rdx)
        addq    $64, %rdx
        subq    $8, %rcx
        cmpq    $8, %rcx
        jae     .Lsc_vec
.Lsc_small:
        cmpq    $4, %rcx
        jb      .Lsc_tail
        vmulpd    (%rdx), %ymm8, %ymm0
        vmovupd %ymm0,    (%rdx)
        addq    $32, %rdx
        subq    $4, %rcx
.Lsc_tail:
        testq   %rcx, %rcx
        jz      .Lsc_done
.Lsc_s:
        vmulsd    (%rdx), %xmm8, %xmm0
        vmovsd  %xmm0,    (%rdx)
        addq    $8, %rdx
        subq    $1, %rcx
        jnz     .Lsc_s
.Lsc_done:

        /* ---------- 2) rank-1 updates B[i,:] += A[k][i]*B[k,:] ---------- */
        cmpq    $2, %r12
        jl      .Lret                   /* m == 1: only the scaling */
        movq    $1, %rbx                /* rbx = k = 1 */
.Lk:
        movq    %rbx, %r9
        imulq   %r10, %r9
        addq    %r15, %r9               /* r9 = &B[k][0]          */
        movq    %rbx, %r8
        imulq   %r12, %r8
        leaq    (%r14,%r8,8), %r8       /* r8 = &A[k][0]          */
        movq    %r15, %rdx              /* rdx = &B[i][0], i = 0  */
        movq    %rbx, %rax              /* rax = k  (i iterations) */
.Li:
        vbroadcastsd (%r8), %ymm1       /* ymm1 = A[k][i]          */
        movq    %r13, %rcx              /* rcx = n                 */
        movq    %rdx, %rsi              /* rsi = dst row pointer   */
        movq    %r9,  %rdi              /* rdi = src row pointer   */
        cmpq    $8, %rcx
        jb      .Lj_small
.Lj_vec:
        vmulpd    (%rdi), %ymm1, %ymm0
        vmulpd  32(%rdi), %ymm1, %ymm2
        vaddpd    (%rsi), %ymm0, %ymm0
        vaddpd  32(%rsi), %ymm2, %ymm2
        vmovupd %ymm0,    (%rsi)
        vmovupd %ymm2,  32(%rsi)
        addq    $64, %rsi
        addq    $64, %rdi
        subq    $8, %rcx
        cmpq    $8, %rcx
        jae     .Lj_vec
.Lj_small:
        cmpq    $4, %rcx
        jb      .Lj_tail
        vmulpd    (%rdi), %ymm1, %ymm0
        vaddpd    (%rsi), %ymm0, %ymm0
        vmovupd %ymm0,    (%rsi)
        addq    $32, %rsi
        addq    $32, %rdi
        subq    $4, %rcx
.Lj_tail:
        testq   %rcx, %rcx
        jz      .Li_next
.Lj_s:
        vmulsd    (%rdi), %xmm1, %xmm0
        vaddsd    (%rsi), %xmm0, %xmm0
        vmovsd  %xmm0,    (%rsi)
        addq    $8, %rsi
        addq    $8, %rdi
        subq    $1, %rcx
        jnz     .Lj_s
.Li_next:
        addq    $8, %r8                 /* next entry of A[k][*]  */
        addq    %r10, %rdx              /* next row of B          */
        subq    $1, %rax
        jnz     .Li

        addq    $1, %rbx
        cmpq    %r12, %rbx
        jl      .Lk

.Lret:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   trmm, .-trmm

        .section .note.GNU-stack,"",@progbits
