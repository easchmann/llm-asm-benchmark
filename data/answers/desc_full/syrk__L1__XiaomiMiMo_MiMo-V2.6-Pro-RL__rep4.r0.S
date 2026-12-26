/*
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A);
 *
 * C : n x n, A : n x m, both row-major.  Only the lower triangle of C
 * (including the diagonal, j <= i) is updated:
 *
 *     C[i][j] = beta * C[i][j] + alpha * sum_k A[i][k] * A[j][k]
 *
 * System V AMD64 ABI:
 *     rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 */

        .text
        .p2align 4
        .globl  syrk
        .type   syrk, @function
syrk:
        /* --- callee-saved registers ------------------------------- */
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* --- register set-up -------------------------------------- */
        movq    %rdi, %r12              /* r12 = n                    */
        movq    %rsi, %r13              /* r13 = m                    */
        movq    %rdx, %r15              /* r15 = C                    */
        movq    %rcx, %r14              /* r14 = A                    */

        vbroadcastsd %xmm0, %ymm15      /* ymm15 = alpha (all lanes)  */
        vbroadcastsd %xmm1, %ymm14      /* ymm14 = beta  (all lanes)  */

        leaq    (,%r13,8), %rdi         /* rdi = A row stride = m*8   */
        leaq    (,%r12,8), %rsi         /* rsi = C row stride = n*8   */

        xorl    %ebp, %ebp              /* i = 0                      */
        movq    %r14, %r8               /* r8  = &A[i][0]             */
        movq    %r15, %r11              /* r11 = &C[i][0]             */

        /* ==== outer loop: i = 0 .. n-1 ============================ */
.Li_loop:
        movq    %r14, %r9               /* r9  = &A[j][0], j runs 0..i */
        movq    %r11, %r10              /* r10 = &C[i][j]              */
        movq    %rbp, %rbx              /* rbx = i, counts down to -1  */

        /* ==== inner loop: j = 0 .. i ============================== */
.Lj_loop:

        /* ---- dot = sum_k A[i][k] * A[j][k] ---------------------- */
        vpxor   %ymm2, %ymm2, %ymm2     /* acc0 = 0                   */
        vpxor   %ymm3, %ymm3, %ymm3     /* acc1 = 0                   */
        vxorpd  %xmm6, %xmm6, %xmm6     /* scalar tail accumulator    */
        movq    %r8, %rax               /* p = &A[i][0]               */
        movq    %r9, %rdx               /* q = &A[j][0]               */
        movq    %r13, %rcx              /* k count left = m           */
        cmpq    $8, %rcx
        jb      .Ldot_small

        .p2align 4
.Ldot_loop:                             /* 8 doubles per iteration    */
        vmovupd (%rax), %ymm0
        vmovupd (%rdx), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm2, %ymm2
        vmovupd 32(%rax), %ymm0
        vmovupd 32(%rdx), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm3, %ymm3
        addq    $64, %rax
        addq    $64, %rdx
        subq    $8, %rcx
        cmpq    $8, %rcx
        jae     .Ldot_loop

.Ldot_small:
        cmpq    $4, %rcx
        jb      .Ldot_tail
        vmovupd (%rax), %ymm0
        vmovupd (%rdx), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm2, %ymm2
        addq    $32, %rax
        addq    $32, %rdx
        subq    $4, %rcx

.Ldot_tail:
        testq   %rcx, %rcx
        jz      .Ldot_reduce
.Ldot_tail_loop:
        vmovsd  (%rax), %xmm0
        vmovsd  (%rdx), %xmm1
        vmulsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm0, %xmm6, %xmm6
        addq    $8, %rax
        addq    $8, %rdx
        decq    %rcx
        jnz     .Ldot_tail_loop

.Ldot_reduce:                           /* horizontal sum -> xmm2[0]  */
        vaddpd  %ymm3, %ymm2, %ymm2
        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2
        vhaddpd %xmm2, %xmm2, %xmm2
        vaddsd  %xmm6, %xmm2, %xmm2     /* xmm2 = dot                 */

        /* ---- C[i][j] = beta*C[i][j] + alpha*dot ----------------- */
        vmulsd  %xmm15, %xmm2, %xmm2    /* alpha * dot                */
        vmovsd  (%r10), %xmm5
        vmulsd  %xmm14, %xmm5, %xmm5    /* beta * C[i][j]             */
        vaddsd  %xmm5, %xmm2, %xmm2
        vmovsd  %xmm2, (%r10)

        /* ---- advance j ------------------------------------------ */
        addq    %rdi, %r9               /* next row of A              */
        addq    $8, %r10                /* next cell of row C[i]      */
        decq    %rbx
        jns     .Lj_loop                /* j = i, i-1, ..., 0         */

        /* ---- advance i ------------------------------------------ */
        addq    %rdi, %r8               /* &A[i+1][0]                 */
        addq    %rsi, %r11              /* &C[i+1][0]                 */
        incq    %rbp
        cmpq    %r12, %rbp
        jb      .Li_loop

        /* ---- epilogue ------------------------------------------- */
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
