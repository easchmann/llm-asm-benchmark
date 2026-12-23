/*
 * long lu(long n, double *A, long *ipiv);
 *
 * In-place LU factorisation with partial pivoting of the n x n matrix A
 * stored row-major (element (i,j) is A[i*n + j]).
 *
 * For k = 0 .. n-1:
 *   - p = first row in k..n-1 with the largest |A[i][k]|  -> ipiv[k] = p
 *   - swap rows k and p over their full length
 *   - store A[i][k] /= A[k][k] for i > k (L below the diagonal)
 *   - A[i][j] -= A[i][k] * A[k][j]  for i > k, j > k
 * If the pivot of a column is zero nothing is swapped or divided in that
 * column.  Returns k+1 for the first column with a zero pivot, else 0.
 *
 * System V AMD64: n = %rdi, A = %rsi, ipiv = %rdx, result in %rax.
 * SSE2 / AVX / AVX2 only, no calls to other functions.
 */

        .text
        .globl  lu
        .type   lu, @function
lu:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r15              /* r15 = n                  */
        movq    %rsi, %r14              /* r14 = A                  */
        movq    %rdx, %r13              /* r13 = ipiv               */
        xorl    %r12d, %r12d            /* r12 = result / sing      */
        movq    %r15, %r10
        salq    $3, %r10                /* r10 = row stride = 8*n   */
        xorl    %ebx, %ebx              /* rbx = k = 0              */
        movq    %r14, %r11              /* r11 = &A[k][k]           */

/* ------------------------------------------------------------------ */
/* column loop                                                        */
/* ------------------------------------------------------------------ */
.Lk_loop:
        cmpq    %r15, %rbx
        jge     .Ldone

        /* ---- p = argmax_{i=k..n-1} |A[i][k]|, first one on ties -- */
        movq    %r11, %rcx              /* rcx walks down column k   */
        movq    %rbx, %r8               /* i = k                     */
        movq    %rbx, %r9               /* p = k                     */
        vxorpd  %xmm0, %xmm0, %xmm0     /* best = 0.0                */
.Lfind:
        vmovsd  (%rcx), %xmm1
        vandpd  .Labs(%rip), %xmm1, %xmm1       /* |A[i][k]|        */
        vcomisd %xmm0, %xmm1                    /* |a| ? best       */
        jbe     .Lfind_next                     /* only strictly bigger updates */
        vmovapd %xmm1, %xmm0
        movq    %r8, %r9
.Lfind_next:
        addq    %r10, %rcx
        incq    %r8
        cmpq    %r15, %r8
        jl      .Lfind

        movq    %r9, (%r13,%rbx,8)      /* ipiv[k] = p               */

        /* ---- zero pivot?  -> swap and divide nothing ------------ */
        vmovq   %xmm0, %rax
        testq   %rax, %rax
        jne     .Lnonzero
        testq   %r12, %r12
        jne     .Lnext_col
        leaq    1(%rbx), %r12           /* first zero pivot: k+1     */
        jmp     .Lnext_col

/* ------------------------------------------------------------------ */
/* swap rows k and p over their full length            /------------- */
.Lnonzero:
        cmpq    %rbx, %r9
        je      .Lno_swap

        movq    %r11, %rdi
        movq    %rbx, %rax
        salq    $3, %rax
        subq    %rax, %rdi              /* rdi = &A[k][0]            */
        movq    %r9, %rsi
        subq    %rbx, %rsi
        imulq   %r10, %rsi
        addq    %rdi, %rsi              /* rsi = &A[p][0]            */
        movq    %r15, %rdx              /* rdx = n elements          */

        cmpq    $4, %rdx
        jl      .Lswap_tail
.Lswap4:
        vmovupd (%rdi), %ymm0
        vmovupd (%rsi), %ymm1
        vmovupd %ymm1, (%rdi)
        vmovupd %ymm0, (%rsi)
        addq    $32, %rdi
        addq    $32, %rsi
        subq    $4, %rdx
        cmpq    $4, %rdx
        jge     .Lswap4
.Lswap_tail:
        cmpq    $2, %rdx
        jl      .Lswap1
        vmovupd (%rdi), %xmm0
        vmovupd (%rsi), %xmm1
        vmovupd %xmm1, (%rdi)
        vmovupd %xmm0, (%rsi)
        addq    $16, %rdi
        addq    $16, %rsi
        subq    $2, %rdx
.Lswap1:
        testq   %rdx, %rdx
        jz      .Lno_swap
        vmovsd  (%rdi), %xmm0
        vmovsd  (%rsi), %xmm1
        vmovsd  %xmm1, (%rdi)
        vmovsd  %xmm0, (%rsi)
.Lno_swap:

        /* ---- divide column k, eliminate column / ---------------- */
        vmovsd  (%r11), %xmm5           /* pivot = A[k][k]           */
        movq    %r15, %r9
        subq    %rbx, %r9
        decq    %r9                     /* r9 = n-k-1 (row width)    */
        leaq    8(%r11), %rbp           /* rbp = &A[k][k+1]          */
        movq    %r11, %rcx              /* rcx = &A[k][k]            */
        leaq    1(%rbx), %r8            /* i = k+1                   */
.Lrow:
        cmpq    %r15, %r8
        jge     .Lnext_col

        addq    %r10, %rcx              /* rcx = &A[i][k]            */
        vmovsd  (%rcx), %xmm1
        vdivsd  %xmm5, %xmm1, %xmm1     /* v = A[i][k] / pivot       */
        vmovsd  %xmm1, (%rcx)           /* store multiplier (L)      */

        movq    %r9, %rdx               /* columns to the right of k */
        testq   %rdx, %rdx
        jz      .Lrow_next
        vbroadcastsd %xmm1, %ymm2       /* v in all four lanes       */
        leaq    8(%rcx), %rsi           /* rsi = &A[i][k+1]          */
        movq    %rbp, %rdi              /* rdi = &A[k][k+1]          */

        cmpq    $4, %rdx
        jl      .Lupd_tail
.Lupd4:
        vmovupd (%rdi), %ymm0           /* A[k][j .. j+3]            */
        vmovupd (%rsi), %ymm3           /* A[i][j .. j+3]            */
        vmulpd  %ymm2, %ymm0, %ymm0     /* v * A[k][j]               */
        vsubpd  %ymm0, %ymm3, %ymm3     /* A[i][j] - v*A[k][j]       */
        vmovupd %ymm3, (%rsi)
        addq    $32, %rdi
        addq    $32, %rsi
        subq    $4, %rdx
        cmpq    $4, %rdx
        jge     .Lupd4
.Lupd_tail:
        cmpq    $2, %rdx
        jl      .Lupd1
        vmovupd (%rdi), %xmm0
        vmovupd (%rsi), %xmm3
        vmulpd  %xmm2, %xmm0, %xmm0
        vsubpd  %xmm0, %xmm3, %xmm3
        vmovupd %xmm3, (%rsi)
        addq    $16, %rdi
        addq    $16, %rsi
        subq    $2, %rdx
.Lupd1:
        testq   %rdx, %rdx
        jz      .Lrow_next
        vmovsd  (%rdi), %xmm0
        vmovsd  (%rsi), %xmm3
        vmulsd  %xmm2, %xmm0, %xmm0
        vsubsd  %xmm0, %xmm3, %xmm3
        vmovsd  %xmm3, (%rsi)
.Lrow_next:
        incq    %r8
        jmp     .Lrow

/* ------------------------------------------------------------------ */
.Lnext_col:
        addq    %r10, %r11              /* &A[k][k] -> &A[k+1][k+1]  */
        addq    $8, %r11
        incq    %rbx
        jmp     .Lk_loop

.Ldone:
        movq    %r12, %rax
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   lu, .-lu

        .section        .rodata
        .align  32
.Labs:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff

        .section        .note.GNU-stack,"",@progbits
