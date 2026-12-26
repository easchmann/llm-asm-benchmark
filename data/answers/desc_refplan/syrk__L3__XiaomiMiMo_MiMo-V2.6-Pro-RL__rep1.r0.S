/*
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A);
 *
 * C (n x n, row major) := beta * C + alpha * A * A^T, lower triangle only.
 *
 * Register map (System V):
 *   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rcx = A base
 *   rbx = m & ~3 (vector trip count)          [callee saved]
 *   r9  = pointer to row i of C                (started from C)
 *   rdx = row index i
 *   r8  = pointer to row i of A                (started from A)
 *   r10 = pointer to row j of A                (starts at A for every i)
 *   r11 = column/row index j , rax = k
 *   ymm2 = accumulator of the dot product, ymm3/xmm3 = temporary
 */

        .text
        .globl  syrk
        .type   syrk, @function
syrk:
        pushq   %rbx                    /* callee saved, holds m & ~3      */

        movq    %rdx, %r9               /* r9 <- C (row pointer)           */
        xorl    %edx, %edx              /* i = 0                           */
        movq    %rcx, %r8               /* r8 <- A (row i pointer)         */
        movq    %rsi, %rbx
        andq    $-4, %rbx               /* rbx = m & ~3                    */

.Louter:
        cmpq    %rdi, %rdx              /* i < n ?  (n >= 1 by contract)   */
        jae     .Ldone

        movq    %rcx, %r10              /* r10 <- A (row j pointer)        */
        xorl    %r11d, %r11d            /* j = 0                           */

.Linner:
        cmpq    %rdx, %r11              /* j <= i ?  (lower triangle)      */
        ja      .Lrow_done

        /* ---------- d = sum_k A[i][k] * A[j][k] ---------- */
        vxorpd  %ymm2, %ymm2, %ymm2
        xorq    %rax, %rax              /* k = 0                           */
        cmpq    %rbx, %rax
        jae     .Lreduce

.Lvec:
        vmovupd (%r8,%rax,8), %ymm3     /* unaligned loads                 */
        vmulpd  (%r10,%rax,8), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        addq    $4, %rax
        cmpq    %rbx, %rax
        jb      .Lvec

.Lreduce:
        /* horizontal sum of the 4 lanes -> xmm2[0] */
        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2             /* (a0+a2, a1+a3)          */
        vshufpd $1, %xmm2, %xmm2, %xmm3         /* (a1+a3, a0+a2)          */
        vaddsd  %xmm3, %xmm2, %xmm2             /* xmm2[0] = full sum      */

        /* ---------- scalar tail k < m ---------- */
        cmpq    %rsi, %rax
        jae     .Lstore
.Lscalar:
        vmovsd  (%r8,%rax,8), %xmm3
        vmulsd  (%r10,%rax,8), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        addq    $1, %rax
        cmpq    %rsi, %rax
        jb      .Lscalar

.Lstore:
        /* C[i][j] = beta * C[i][j] + alpha * d */
        vmovsd  (%r9,%r11,8), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3             /* beta * C                */
        vmulsd  %xmm0, %xmm2, %xmm2             /* alpha * d               */
        vaddsd  %xmm2, %xmm3, %xmm3
        vmovsd  %xmm3, (%r9,%r11,8)

        /* next column j: advance row j of A */
        leaq    (%r10,%rsi,8), %r10
        incq    %r11
        jmp     .Linner

.Lrow_done:
        /* next row i: advance row of C and row i of A */
        leaq    (%r9,%rdi,8), %r9
        leaq    (%r8,%rsi,8), %r8
        incq    %rdx
        jmp     .Louter

.Ldone:
        vzeroupper
        popq    %rbx
        ret

        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
