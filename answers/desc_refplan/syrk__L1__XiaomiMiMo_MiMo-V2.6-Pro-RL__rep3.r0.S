/*
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A);
 *
 * System V AMD64: n=rdi, m=rsi, alpha=xmm0, beta=xmm1, C=rdx, A=rcx
 *
 * C is n x n (row-major), A is n x m (row-major).
 * Only the lower triangle of C (j <= i) is updated:
 *      C[i][j] = beta * C[i][j] + alpha * sum_k A[i][k] * A[j][k]
 *
 * Registers:
 *   rdi  = n                     rsi = m
 *   rcx  = A base                rdx = row index i (after r9 takes C)
 *   r9   = &C[i][0]              r8  = &A[i][0]
 *   r10  = &A[j][0]              r11 = column index j
 *   rax  = k index / scratch     rbx = m & ~3  (vector k limit, callee-saved)
 *   xmm0 = alpha                 xmm1 = beta
 *   ymm2 = dot-product acc.      ymm3 = scratch
 */

        .text
        .globl  syrk
        .type   syrk, @function
        .p2align 4
syrk:
        pushq   %rbx                     /* only callee-saved reg used */

        movq    %rdx, %r9                /* r9  = pointer to current C row */
        movq    %rcx, %r8                /* r8  = pointer to row i of A   */
        movq    %rsi, %rbx
        andq    $-4, %rbx                /* k vector limit = m & ~3       */
        xorl    %edx, %edx               /* i = 0                         */

.Li_loop:
        cmpq    %rdi, %rdx               /* while (i < n)                 */
        jge     .Li_done

        xorl    %r11d, %r11d             /* j = 0                         */
        movq    %rcx, %r10               /* r10 = row j of A (starts at A) */

.Lj_loop:
        cmpq    %rdx, %r11               /* while (j <= i)                */
        jg      .Lj_done

        /* ---- dot product d = A[i] . A[j] ---- */
        vxorpd  %ymm2, %ymm2, %ymm2
        xorl    %eax, %eax               /* k = 0                         */
        testq   %rbx, %rbx
        jz      .Lk_scalar               /* m < 4: no vector work         */

.Lk_vec:                                 /* k += 4, k < m & ~3            */
        vmovupd (%r8,%rax,8), %ymm3      /* A[i][k..k+3] (unaligned)      */
        vmulpd  (%r10,%rax,8), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        addq    $4, %rax
        cmpq    %rbx, %rax
        jl      .Lk_vec

        /* horizontal sum of ymm2 into lanes 0 and 1 */
        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2
        vshufpd $1, %xmm2, %xmm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2

.Lk_scalar:                              /* scalar tail: k < m            */
        cmpq    %rsi, %rax
        jge     .Lk_done
.Lk_sc:
        vmovsd  (%r8,%rax,8), %xmm3
        vmulsd  (%r10,%rax,8), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        addq    $1, %rax
        cmpq    %rsi, %rax
        jl      .Lk_sc

.Lk_done:
        /* C[i][j] = beta * C[i][j] + alpha * d */
        vmulsd  %xmm2, %xmm0, %xmm2      /* alpha * d                     */
        vmovsd  (%r9,%r11,8), %xmm3      /* C[i][j]                       */
        vmulsd  %xmm3, %xmm1, %xmm3      /* beta * C[i][j]                */
        vaddsd  %xmm2, %xmm3, %xmm3
        vmovsd  %xmm3, (%r9,%r11,8)

        leaq    (%r10,%rsi,8), %r10      /* r10 += 8*m  (next row of A)   */
        addq    $1, %r11                 /* j++                           */
        jmp     .Lj_loop

.Lj_done:
        leaq    (%r8,%rsi,8), %r8        /* r8  += 8*m  (row i+1 of A)    */
        leaq    (%r9,%rdi,8), %r9        /* r9  += 8*n  (row i+1 of C)    */
        addq    $1, %rdx                 /* i++                           */
        jmp     .Li_loop

.Li_done:
        vzeroupper
        popq    %rbx
        ret

        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
