/*
 * void trmm(long m, long n, double alpha, const double *A, double *B);
 *
 *   B := alpha * A^T * B
 *
 *   A : m x m, row-major, unit lower triangular.  Only A[k][i] with k > i
 *       is meaningful; the diagonal is implicitly 1 and everything above the
 *       diagonal is ignored.
 *   B : m x n, row-major, updated in place (A and B never overlap).
 *
 * With A unit lower triangular, (A^T) is unit upper triangular and
 *
 *    result[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] ).
 *
 * Row i of the result only needs the rows k >= i, i.e. rows that have not
 * been written yet when rows are processed in increasing order of i.  Hence
 * the result may be stored in place row by row from i = 0 upwards.
 *
 * Rows are updated in chunks of 4 (AVX), 2 (SSE) and 1 (scalar) columns,
 * with the partial sum kept in a register over the k loop.
 */

        .text
        .globl  trmm
        .type   trmm, @function
        .p2align 4
trmm:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* System V: rdi=m  rsi=n  xmm0=alpha  rdx=A  rcx=B */
        movq    %rdi, %r15              /* r15 = m */
        movq    %rsi, %r14              /* r14 = n */
        movq    %rdx, %r12              /* r12 = A (base, kept for clarity) */
        movq    %rcx, %r13              /* r13 = B (base) */

        /* ymm7 = [alpha,alpha,alpha,alpha] ; xmm7 = [alpha,alpha] */
        vmovddup        %xmm0, %xmm7
        vinsertf128     $1, %xmm7, %ymm7, %ymm7

        leaq    (,%r15,8), %r8          /* r8  = 8*m     : step down an A column */
        leaq    (,%r14,8), %r9          /* r9  = 8*n     : step to next B row     */
        leaq    8(%r8), %r11            /* r11 = 8*(m+1) : step between A[i][i]   */

        xorq    %rbx, %rbx              /* i = 0 */
        movq    %r12, %rdx              /* rdx = &A[i][i]  (walking diagonal) */
        movq    %r13, %rbp              /* rbp = &B[i][0]  (walking row)      */

        .p2align 4
.Lrow:
        cmpq    %r15, %rbx
        jge     .Ldone

        movq    %rbp, %rdi              /* rdi = &B[i][j], j = 0      */
        movq    %r14, %rsi              /* rsi = elements left in row */

        .p2align 4
.Lc4:                                   /* ---- chunks of 4 columns ---- */
        cmpq    $4, %rsi
        jl      .Lc2
        leaq    (%rdi,%r9), %r10        /* r10 = &B[i+1][j]            */
        leaq    (%rdx,%r8), %rax        /* rax = &A[i+1][i]            */
        vmovupd (%rdi), %ymm0           /* acc = B[i][j..j+3]          */
        movq    %r15, %rcx
        subq    %rbx, %rcx
        decq    %rcx                    /* rcx = m-1-i  terms          */
        testq   %rcx, %rcx
        jle     .Lc4s
.Lc4k:
        vbroadcastsd (%rax), %ymm1      /* A[k][i]                     */
        vmovupd (%r10), %ymm2           /* B[k][j..j+3]                */
        vmulpd  %ymm1, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    %r8, %rax               /* next row of the A column    */
        addq    %r9, %r10               /* next row of B               */
        decq    %rcx
        jnz     .Lc4k
.Lc4s:
        vmulpd  %ymm7, %ymm0, %ymm0     /* scale by alpha              */
        vmovupd %ymm0, (%rdi)
        addq    $32, %rdi
        subq    $4, %rsi
        jmp     .Lc4

        .p2align 4
.Lc2:                                   /* ---- chunks of 2 columns ---- */
        cmpq    $2, %rsi
        jl      .Lc1
        leaq    (%rdi,%r9), %r10
        leaq    (%rdx,%r8), %rax
        vmovupd (%rdi), %xmm0
        movq    %r15, %rcx
        subq    %rbx, %rcx
        decq    %rcx
        testq   %rcx, %rcx
        jle     .Lc2s
.Lc2k:
        vmovddup (%rax), %xmm1
        vmovupd (%r10), %xmm2
        vmulpd  %xmm1, %xmm2, %xmm2
        vaddpd  %xmm2, %xmm0, %xmm0
        addq    %r8, %rax
        addq    %r9, %r10
        decq    %rcx
        jnz     .Lc2k
.Lc2s:
        vmulpd  %xmm7, %xmm0, %xmm0
        vmovupd %xmm0, (%rdi)
        addq    $16, %rdi
        subq    $2, %rsi
        jmp     .Lc2

        .p2align 4
.Lc1:                                   /* ---- scalar tail ---- */
        cmpq    $1, %rsi
        jl      .Lnext
        leaq    (%rdi,%r9), %r10
        leaq    (%rdx,%r8), %rax
        vmovsd  (%rdi), %xmm0           /* acc = B[i][j] */
        movq    %r15, %rcx
        subq    %rbx, %rcx
        decq    %rcx
        testq   %rcx, %rcx
        jle     .Lc1s
.Lc1k:
        vmovsd  (%rax), %xmm1           /* A[k][i] */
        vmulsd  (%r10), %xmm1, %xmm2    /* A[k][i] * B[k][j] */
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    %r8, %rax
        addq    %r9, %r10
        decq    %rcx
        jnz     .Lc1k
.Lc1s:
        vmulsd  %xmm7, %xmm0, %xmm0     /* scale by alpha */
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        subq    $1, %rsi
        jmp     .Lc1

.Lnext:
        incq    %rbx                    /* i++                        */
        addq    %r9, %rbp               /* next row of B              */
        addq    %r11, %rdx              /* next diagonal entry of A   */
        jmp     .Lrow

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   trmm, .-trmm

        .section .note.GNU-stack,"",@progbits
