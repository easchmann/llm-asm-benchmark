/*
 * void trmm(long m, long n, double alpha, const double *A, double *B);
 *
 * Computes  B := alpha * A^T * B
 *
 *   A : m x m, row-major, unit lower triangular:
 *         A[k][i] = 0 (k < i), A[i][i] = 1, and the stored entries
 *         A[k][i] with k > i are used; all other stored values are ignored.
 *   B : m x n, row-major, updated in place (A and B do not overlap).
 *
 *   result[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
 *
 * The rows of B are produced in increasing i order.  Row i is written only
 * after the rows k > i that it still needs have been read in their original
 * form (those rows are written later, in their own iteration), and rows k < i
 * are never read again.  Hence the update may be performed in place.
 *
 * Columns of row i are processed in blocks of 16 (4 AVX accumulators of 4
 * doubles each), then in a block of 4, then one column at a time.  The k-loop
 * is innermost: A[k][i] is broadcast once per iteration and the matching
 * parts of rows of B are streamed with vfmadd231pd (AVX+FMA).
 *
 * Register usage:
 *   r8 = m                         r9  = n
 *   r12 = B                        r13 = A
 *   rbx = 8*m (row stride of A)    r15 = 8*n (row stride of B)
 *   r14 = i                        r11 = j
 *   rsi = &B[i][0]                 rdx = &A[i+1][i]   rcx = &B[i+1][0]
 *   rbp = m-1-i  (# of k terms)    r10, rax, rdi = loop ptrs / counter
 *   ymm13 = alpha (broadcast)      ymm12 = A[k][i] (broadcast)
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

        movq    %rdi, %r8               /* r8  = m */
        movq    %rsi, %r9               /* r9  = n */
        movq    %rdx, %r13              /* r13 = A */
        movq    %rcx, %r12              /* r12 = B */

        testq   %r8, %r8
        jle     .Lret
        testq   %r9, %r9
        jle     .Lret

        movq    %r8, %rbx
        salq    $3, %rbx                /* rbx = 8*m : stride of a row of A */
        movq    %r9, %r15
        salq    $3, %r15                /* r15 = 8*n : stride of a row of B */

        vbroadcastsd %xmm0, %ymm13      /* ymm13 = alpha repeated 4 times */

        xorq    %r14, %r14              /* i = 0 */

        .p2align 4
.Liloop:
        cmpq    %r8, %r14
        jge     .Lret

        /* rsi = &B[i][0] */
        movq    %r14, %rax
        imulq   %r15, %rax
        leaq    (%r12,%rax), %rsi

        /* rdx = &A[i+1][i]  (never dereferenced when i == m-1) */
        leaq    1(%r14), %rax
        imulq   %r8, %rax
        addq    %r14, %rax
        leaq    (%r13,%rax,8), %rdx

        /* rcx = &B[i+1][0]  (never dereferenced when i == m-1) */
        movq    %r14, %rax
        incq    %rax
        imulq   %r15, %rax
        leaq    (%r12,%rax), %rcx

        /* rbp = m - 1 - i : number of k terms for this row */
        movq    %r8, %rbp
        subq    %r14, %rbp
        decq    %rbp

        xorq    %r11, %r11              /* j = 0 */

        /* ---------------- blocks of 16 columns ---------------- */
        .p2align 4
.Lj16:
        movq    %r9, %rax
        subq    %r11, %rax              /* columns still remaining */
        cmpq    $16, %rax
        jb      .Lj4

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        leaq    (%rcx,%r11,8), %rax     /* &B[i+1][j] */
        movq    %rdx, %r10              /* &A[i+1][i] */
        movq    %rbp, %rdi
        testq   %rdi, %rdi
        jz      .Lk16end

        .p2align 4
.Lk16:
        vbroadcastsd (%r10), %ymm12
        vfmadd231pd  0(%rax), %ymm12, %ymm0
        vfmadd231pd 32(%rax), %ymm12, %ymm1
        vfmadd231pd 64(%rax), %ymm12, %ymm2
        vfmadd231pd 96(%rax), %ymm12, %ymm3
        addq    %rbx, %r10              /* next row of A */
        addq    %r15, %rax              /* next row of B */
        decq    %rdi
        jnz     .Lk16

.Lk16end:
        vaddpd   0(%rsi,%r11,8), %ymm0, %ymm0   /* + B[i][j..] */
        vaddpd  32(%rsi,%r11,8), %ymm1, %ymm1
        vaddpd  64(%rsi,%r11,8), %ymm2, %ymm2
        vaddpd  96(%rsi,%r11,8), %ymm3, %ymm3
        vmulpd  %ymm13, %ymm0, %ymm0            /* * alpha */
        vmulpd  %ymm13, %ymm1, %ymm1
        vmulpd  %ymm13, %ymm2, %ymm2
        vmulpd  %ymm13, %ymm3, %ymm3
        vmovupd %ymm0,  0(%rsi,%r11,8)           /* store */
        vmovupd %ymm1, 32(%rsi,%r11,8)
        vmovupd %ymm2, 64(%rsi,%r11,8)
        vmovupd %ymm3, 96(%rsi,%r11,8)
        addq    $16, %r11
        jmp     .Lj16

        /* ---------------- blocks of 4 columns ---------------- */
        .p2align 4
.Lj4:
        movq    %r9, %rax
        subq    %r11, %rax
        cmpq    $4, %rax
        jb      .Lj1

        vxorpd  %ymm0, %ymm0, %ymm0
        leaq    (%rcx,%r11,8), %rax
        movq    %rdx, %r10
        movq    %rbp, %rdi
        testq   %rdi, %rdi
        jz      .Lk4end

        .p2align 4
.Lk4:
        vbroadcastsd (%r10), %ymm12
        vfmadd231pd (%rax), %ymm12, %ymm0
        addq    %rbx, %r10
        addq    %r15, %rax
        decq    %rdi
        jnz     .Lk4

.Lk4end:
        vaddpd  (%rsi,%r11,8), %ymm0, %ymm0
        vmulpd  %ymm13, %ymm0, %ymm0
        vmovupd %ymm0, (%rsi,%r11,8)
        addq    $4, %r11
        jmp     .Lj4

        /* ---------------- the remaining 1..3 columns ---------------- */
.Lj1:
        cmpq    %r9, %r11
        jge     .Linext

        .p2align 4
.Lcol:
        leaq    (%rsi,%r11,8), %rdi     /* &B[i][j]    */
        leaq    (%rcx,%r11,8), %rax     /* &B[i+1][j]  */
        vxorpd  %xmm0, %xmm0, %xmm0     /* sum = 0 */
        movq    %rdx, %r10              /* &A[i+1][i] */
        movq    %rbp, %rcx              /* counter (rcx is free here) */
        testq   %rcx, %rcx
        jz      .Lk1end

.Lk1:
        vmovsd  (%r10), %xmm1
        vmulsd  (%rax), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    %rbx, %r10
        addq    %r15, %rax
        decq    %rcx
        jnz     .Lk1

.Lk1end:
        vmovsd  (%rdi), %xmm1
        vaddsd  %xmm0, %xmm1, %xmm1
        vmulsd  %xmm13, %xmm1, %xmm1    /* xmm13 = alpha */
        vmovsd  %xmm1, (%rdi)
        incq    %r11
        cmpq    %r9, %r11
        jl      .Lcol

        .p2align 4
.Linext:
        incq    %r14
        jmp     .Liloop

.Lret:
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
