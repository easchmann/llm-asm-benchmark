/*
 * void trmm(long m, long n, double alpha, const double *A, double *B);
 *
 * Computes  B := alpha * A^T * B
 *
 *   A : m x m, row-major, unit lower triangular.
 *   B : m x n, row-major, updated in place.
 *
 *   result[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
 *
 * Rows are produced in increasing i order.  Row i reads rows k > i which
 * have not yet been written (they are written in later iterations), so
 * the update is safe in place.
 *
 * Columns of row i are processed in blocks of 16, then 4, then 1 at a time.
 * The k-loop is innermost: A[k][i] is broadcast once per iteration.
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

        vbroadcastsd %xmm0, %ymm13      /* ymm13 = alpha x4 */

        xorq    %r14, %r14              /* i = 0 */

        .p2align 4
.Liloop:
        cmpq    %r8, %r14
        jge     .Lret

        /* rsi = &B[i][0] */
        movq    %r14, %rax
        imulq   %r15, %rax
        leaq    (%r12,%rax), %rsi

        /* rdx = &A[i+1][i]  (address only; never dereferenced when k-count is 0) */
        leaq    1(%r14), %rax
        imulq   %r8, %rax
        addq    %r14, %rax
        leaq    (%r13,%rax,8), %rdx

        /* rcx = &B[i+1][0]  (address only; never dereferenced when k-count is 0) */
        movq    %r14, %rax
        incq    %rax
        imulq   %r15, %rax
        leaq    (%r12,%rax), %rcx

        /* rbp = m - 1 - i : number of k terms for this row */
        movq    %r8, %rbp
        subq    %r14, %rbp
        decq    %rbp

        xorq    %r11, %r11              /* j = 0 */

        /* ================= blocks of 16 columns ================= */
        .p2align 4
.Lj16:
        movq    %r9, %rax
        subq    %r11, %rax
        cmpq    $16, %rax
        jb      .Lj4

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        leaq    (%rcx,%r11,8), %rax     /* &B[i+1][j] */
        movq    %rdx, %r10              /* &A[i+1][i] */
        movq    %rbp, %rdi              /* counter */
        testq   %rdi, %rdi
        jz      .Lk16end

        .p2align 4
.Lk16:
        vbroadcastsd (%r10), %ymm12
        vmulpd  0(%rax), %ymm12, %ymm4
        vmulpd 32(%rax), %ymm12, %ymm5
        vmulpd 64(%rax), %ymm12, %ymm6
        vmulpd 96(%rax), %ymm12, %ymm7
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        addq    %rbx, %r10
        addq    %r15, %rax
        decq    %rdi
        jnz     .Lk16

.Lk16end:
        vaddpd  0(%rsi,%r11,8), %ymm0, %ymm0   /* + B[i][j..] */
        vaddpd 32(%rsi,%r11,8), %ymm1, %ymm1
        vaddpd 64(%rsi,%r11,8), %ymm2, %ymm2
        vaddpd 96(%rsi,%r11,8), %ymm3, %ymm3
        vmulpd  %ymm13, %ymm0, %ymm0            /* * alpha */
        vmulpd  %ymm13, %ymm1, %ymm1
        vmulpd  %ymm13, %ymm2, %ymm2
        vmulpd  %ymm13, %ymm3, %ymm3
        vmovupd %ymm0,  0(%rsi,%r11,8)          /* store */
        vmovupd %ymm1, 32(%rsi,%r11,8)
        vmovupd %ymm2, 64(%rsi,%r11,8)
        vmovupd %ymm3, 96(%rsi,%r11,8)
        addq    $16, %r11
        jmp     .Lj16

        /* ================= blocks of 4 columns ================= */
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
        vmulpd  (%rax), %ymm12, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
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

        /* ============ remaining 1..3 columns, scalar ============ */
.Lj1:
        cmpq    %r9, %r11
        jge     .Linext

        .p2align 4
.Lcol:
        leaq    (%rcx,%r11,8), %rax     /* &B[i+1][j] : rcx is preserved! */
        vxorpd  %xmm0, %xmm0, %xmm0     /* sum = 0 */
        movq    %rdx, %r10              /* &A[i+1][i] */
        movq    %rbp, %rdi              /* counter in rdi, NOT rcx */
        testq   %rdi, %rdi
        jz      .Lk1end

.Lk1:
        vmovsd  (%r10), %xmm1
        vmulsd  (%rax), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    %rbx, %r10
        addq    %r15, %rax
        decq    %rdi
        jnz     .Lk1

.Lk1end:
        vmovsd  (%rsi,%r11,8), %xmm1    /* B[i][j] */
        vaddsd  %xmm0, %xmm1, %xmm1
        vmulsd  %xmm13, %xmm1, %xmm1    /* * alpha */
        vmovsd  %xmm1, (%rsi,%r11,8)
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
