/*
 * long lu(long n, double *A, long *ipiv);
 *
 * In-place LU factorisation with partial pivoting for a row-major
 * n x n matrix:
 *
 *      P A = L U      L unit lower triangular, U upper triangular,
 *
 * where P applies the row interchanges k <-> ipiv_k for k = 0 .. n-1
 * in this order.  ipiv_k is the smallest i >= k that attains
 * max_{i' >= k} |A^(k)_{i' k}|.  If that pivot is 0 the step interchanges
 * and divides nothing and continues with column k+1.  The function returns
 * k+1 for the first k with a zero pivot, or 0 if there is none.
 *
 * Storage on return: A_ij = L_ij for i > j, A_ij = U_ij for i <= j.
 *
 * x86-64, System V ABI, GNU as (AT&T syntax), SSE2/AVX/AVX2 only.
 */

        .text
        .globl  lu
        .type   lu, @function
lu:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r15                  /* r15 = n                     */
        movq    %rsi, %r14                  /* r14 = A                     */
        movq    %rdx, %r13                  /* r13 = ipiv                  */
        movq    %r15, %r8
        shlq    $3, %r8                     /* r8  = 8*n  (row stride)     */
        movabsq $0x7fffffffffffffff, %rdx   /* rdx = sign-clearing mask    */

        xorl    %ebx, %ebx                  /* info = 0                    */
        xorl    %r12d, %r12d                /* k = 0                       */
        movq    %r14, %r10                  /* r10 = &A[k][0]              */

/* ------------------------------------------------------------------ */
/* main loop over the elimination steps k = 0 .. n-1                   */
/* ------------------------------------------------------------------ */
.Lmain:
        cmpq    %r15, %r12
        jae     .Ldone

        leaq    (%r10,%r12,8), %r9          /* r9 = &A[k][k]               */

        /* ---------- pivot search: smallest p >= k maximising |A[p][k]| -
         * (magnitudes are compared as unsigned bit patterns with the sign
         *  bit cleared, which orders non-negative doubles correctly)
         */
        movq    (%r9), %rax
        andq    %rdx, %rax
        movq    %rax, %r11                  /* best magnitude (|A[k][k]|)  */
        movq    %r12, %rcx                  /* p = k                       */
        leaq    (%r9,%r8), %rsi             /* rsi = &A[k+1][k]            */
        movq    %r12, %rdi
        incq    %rdi                        /* i = k+1                     */
.Lsearch:
        cmpq    %r15, %rdi
        jae     .Lsearchdone
        movq    (%rsi), %rax
        andq    %rdx, %rax
        cmpq    %r11, %rax
        jbe     .Lsearchnext                /* strict > keeps first index  */
        movq    %rax, %r11
        movq    %rdi, %rcx
.Lsearchnext:
        addq    %r8, %rsi
        incq    %rdi
        jmp     .Lsearch

.Lsearchdone:
        movq    %rcx, (%r13,%r12,8)         /* ipiv[k] = p                 */
        testq   %r11, %r11
        jnz     .Lnonzero

        /* ---------- zero pivot: interchange and divide nothing -------- */
        testq   %rbx, %rbx                  /* remember the first one only */
        jnz     .Lnextk
        leaq    1(%r12), %rbx               /* info = k+1                  */
        jmp     .Lnextk

.Lnonzero:
        /* ---------- row interchange k <-> p (whole rows) ------------- */
        cmpq    %r12, %rcx
        je      .Lnoswap
        movq    %rcx, %rax
        imulq   %r8, %rax                   /* p * stride                  */
        addq    %r14, %rax                  /* rax = &A[p][0]              */
        movq    %r10, %r11                  /* r11 = &A[k][0]              */
        movq    %r15, %rcx                  /* rcx = n                     */
.Lswap:
        cmpq    $4, %rcx
        jb      .Lswap2
        vmovupd (%r11), %ymm0
        vmovupd (%rax), %ymm1
        vmovupd %ymm1, (%r11)
        vmovupd %ymm0, (%rax)
        addq    $32, %r11
        addq    $32, %rax
        subq    $4, %rcx
        jmp     .Lswap
.Lswap2:
        cmpq    $2, %rcx
        jb      .Lswap1
        vmovupd (%r11), %xmm0
        vmovupd (%rax), %xmm1
        vmovupd %xmm1, (%r11)
        vmovupd %xmm0, (%rax)
        addq    $16, %r11
        addq    $16, %rax
        subq    $2, %rcx
.Lswap1:
        testq   %rcx, %rcx
        jz      .Lnoswap
        vmovsd  (%r11), %xmm0
        vmovsd  (%rax), %xmm1
        vmovsd  %xmm1, (%r11)
        vmovsd  %xmm0, (%rax)
.Lnoswap:

        /* ---------- store multipliers: A[i][k] /= A[k][k] ----------- */
        vmovsd  (%r9), %xmm8                /* xmm8 = pivot = A[k][k]      */
        leaq    (%r9,%r8), %rsi             /* rsi = &A[k+1][k]            */
        movq    %r12, %rdi
        incq    %rdi
.Ldiv:
        cmpq    %r15, %rdi
        jae     .Ldivdone
        vmovsd  (%rsi), %xmm0
        vdivsd  %xmm8, %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi)
        addq    %r8, %rsi
        incq    %rdi
        jmp     .Ldiv
.Ldivdone:

        /* ---------- trailing submatrix update ----------------------- */
        leaq    (%r10,%r8), %rsi            /* rsi = &A[k+1][0]            */
        movq    %r12, %rdi
        incq    %rdi                        /* i = k+1                     */
.Lupdrow:
        cmpq    %r15, %rdi
        jae     .Lupddone
        vbroadcastsd (%rsi,%r12,8), %ymm0   /* 4x A[i][k]                  */
        leaq    8(%r9), %r11                /* &A[k][k+1]                  */
        leaq    8(%rsi,%r12,8), %rax        /* &A[i][k+1]                  */
        movq    %r15, %rcx
        subq    %r12, %rcx
        decq    %rcx                        /* len = n-k-1                 */
.Lupdi:
        cmpq    $4, %rcx
        jb      .Lupdi2
        vmovupd (%r11), %ymm1
        vmovupd (%rax), %ymm2
        vmulpd  %ymm0, %ymm1, %ymm1         /* mult * A[k][j]              */
        vsubpd  %ymm1, %ymm2, %ymm2         /* A[i][j] - mult*A[k][j]      */
        vmovupd %ymm2, (%rax)
        addq    $32, %r11
        addq    $32, %rax
        subq    $4, %rcx
        jmp     .Lupdi
.Lupdi2:
        cmpq    $2, %rcx
        jb      .Lupdi1
        vmovupd (%r11), %xmm1
        vmovupd (%rax), %xmm2
        vmulpd  %xmm0, %xmm1, %xmm1
        vsubpd  %xmm1, %xmm2, %xmm2
        vmovupd %xmm2, (%rax)
        addq    $16, %r11
        addq    $16, %rax
        subq    $2, %rcx
.Lupdi1:
        testq   %rcx, %rcx
        jz      .Lupdnext
        vmovsd  (%r11), %xmm1
        vmovsd  (%rax), %xmm2
        vmulsd  %xmm0, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%rax)
.Lupdnext:
        addq    %r8, %rsi
        incq    %rdi
        jmp     .Lupdrow
.Lupddone:

/* ------------------------------------------------------------------ */
.Lnextk:
        addq    %r8, %r10                   /* r10 = &A[k+1][0]            */
        incq    %r12
        jmp     .Lmain

.Ldone:
        movq    %rbx, %rax                  /* return info                 */
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   lu, .-lu

        .section .note.GNU-stack,"",@progbits
