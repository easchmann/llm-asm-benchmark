/*
 * long cholesky(long n, double *A);
 *
 * In-place Cholesky factorisation of the symmetric matrix A (n x n, row major):
 * only the lower triangle (diagonal included) of A is read, and the lower
 * triangle of A is overwritten with the lower triangular factor L (positive
 * diagonal).  The strict upper triangle is left untouched.
 *
 * Returns 0 on success.  If A is not positive definite, returns k+1, where k is
 * the smallest index for which the leading (k+1)x(k+1) block is not positive
 * definite; A may then be partly overwritten.
 *
 * x86-64 / System V ABI, AVX (no AVX-512), no external calls.
 *
 * Registers:
 *   rbx = n                       r12 = 8*n  (row stride in bytes)
 *   r13 = A                       r11 = A + n*stride  (one past last row)
 *   r14 = j  (column/row index)   r15 = &A[j][0]
 *   rbp = &A[i][0]                xmm7 = L[j][j]
 *   rax,rdx,rcx = scratch used by the dot-product code
 */

        .text
        .p2align 4
        .globl  cholesky
        .type   cholesky, @function
cholesky:

        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        xorl    %eax, %eax              /* default return value: 0      */
        testq   %rdi, %rdi
        jle     .Ldone                  /* n <= 0: nothing to do        */

        movq    %rdi, %rbx              /* rbx = n                      */
        movq    %rsi, %r13              /* r13 = A                      */
        movq    %rdi, %r12
        shlq    $3, %r12                /* r12 = 8*n = row stride       */

        movq    %rbx, %rax
        mulq    %r12                    /* rax = 8*n*n                  */
        addq    %r13, %rax              /* rax = A + n*(8n)             */
        movq    %rax, %r11              /* r11 = one past the last row  */

        xorq    %r14, %r14              /* j = 0                        */
        movq    %r13, %r15              /* r15 = &A[j][0]               */

.Ljloop:

        movq    %r15, %rbp              /* rbp = &A[i][0], i from j on  */

.Liloop:

        /* ---------- dot = sum_{k=0..j-1} A[i][k] * A[j][k] ---------- */

        movq    %rbp, %rax              /* rax -> row i                 */
        movq    %r15, %rdx              /* rdx -> row j                 */
        movq    %r14, %rcx              /* rcx = j elements             */

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1

        cmpq    $8, %rcx
        jb      .Ldot_red

.Ldot_vec:
        vmovupd (%rax),   %ymm2
        vmovupd 32(%rax), %ymm3
        vmulpd  (%rdx),   %ymm2, %ymm2
        vmulpd  32(%rdx), %ymm3, %ymm3
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $64, %rax
        addq    $64, %rdx
        subq    $8,  %rcx
        cmpq    $8,  %rcx
        jae     .Ldot_vec

.Ldot_red:
        vextractf128 $1, %ymm0, %xmm2   /* horizontal reduction        */
        vextractf128 $1, %ymm1, %xmm3
        vaddpd  %xmm2, %xmm0, %xmm0
        vaddpd  %xmm3, %xmm1, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0     /* xmm0 = accumulated dot      */

        testq   %rcx, %rcx              /* remaining 0..7 elements     */
        jz      .Ldot_end

.Ldot_scal:
        vmovsd  (%rax), %xmm2
        vmulsd  (%rdx), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    $8, %rax
        addq    $8, %rdx
        decq    %rcx
        jnz     .Ldot_scal

.Ldot_end:

        cmpq    %r15, %rbp
        je      .Ldiag                  /* i = j : diagonal entry      */

        /* i > j : L[i][j] = (A[i][j] - dot) / L[j][j]                 */
        leaq    (%rbp,%r14,8), %rdi     /* &A[i][j]                    */
        vmovsd  (%rdi), %xmm1
        vsubsd  %xmm0, %xmm1, %xmm1
        vdivsd  %xmm7, %xmm1, %xmm1
        vmovsd  %xmm1, (%rdi)
        jmp     .Linext

.Ldiag:
        /* i == j : d = A[j][j] - dot must be strictly positive         */
        leaq    (%r15,%r14,8), %rdi     /* &A[j][j]                    */
        vmovsd  (%rdi), %xmm1
        vsubsd  %xmm0, %xmm1, %xmm2     /* d                           */
        vucomisd .Lzero(%rip), %xmm2
        jbe     .Lnotpd                 /* d <= 0  or  d is NaN        */
        vsqrtsd %xmm2, %xmm2, %xmm7     /* xmm7 = L[j][j]              */
        vmovsd  %xmm7, (%rdi)

.Linext:
        addq    %r12, %rbp              /* next row of the column      */
        cmpq    %r11, %rbp
        jb      .Liloop

        addq    %r12, %r15              /* next column                 */
        incq    %r14
        cmpq    %rbx, %r14
        jl      .Ljloop

        xorl    %eax, %eax              /* success: return 0           */
        jmp     .Ldone

.Lnotpd:
        leaq    1(%r14), %rax           /* return j + 1                */

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   cholesky, .-cholesky

        .section .rodata
        .align 8
.Lzero:
        .double 0.0
