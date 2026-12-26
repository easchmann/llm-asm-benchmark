/*
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A);
 *
 * C is n x n, A is n x m, row major.
 *   for i in 0..n-1:
 *     for j in 0..i:
 *       C[i][j] = beta * C[i][j] + alpha * sum_k A[i][k] * A[j][k]
 * Entries j > i are never touched.
 *
 * System V AMD64: rdi=n, rsi=m, rdx=C, rcx=A, xmm0=alpha, xmm1=beta
 */

        .text
        .globl  syrk
        .type   syrk, @function
        .p2align 4
syrk:
        pushq   %rbx

        movq    %rdx, %r9               /* r9  = &C[i][0] (row pointer of C)  */
        movq    %rcx, %r8               /* r8  = &A[i][0] (row pointer of A)  */
        xorl    %edx, %edx              /* i   = 0                             */
        movq    %rsi, %rbx
        andq    $-4, %rbx               /* rbx = m & -4 : vector length        */

        .p2align 4
.Louter:                                /* ---- row i loop -------------------- */
        xorq    %r11, %r11              /* j = 0                               */
        movq    %rcx, %r10              /* r10 = &A[j][0] = A[0] for each i    */

        .p2align 4
.Linner:                                /* ---- lower triangle j = 0..i ------- */
        vxorpd  %ymm2, %ymm2, %ymm2     /* accumulator = 0                     */
        xorq    %rax, %rax              /* k = 0                               */
        cmpq    %rbx, %rax
        jge     .Lreduce                /* no vector part (m < 4)              */

        .p2align 4
.Lvec:                                  /* vector dot product, 4 doubles/step  */
        vmovupd (%r8,%rax,8), %ymm3     /* A[i][k..k+3]                        */
        vmulpd  (%r10,%rax,8), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        addq    $4, %rax
        cmpq    %rbx, %rax
        jl      .Lvec

.Lreduce:                               /* horizontal reduction -> xmm2[0]     */
        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2     /* [a0+a2, a1+a3]                      */
        vpermilpd $1, %xmm2, %xmm3      /* swap                                */
        vaddpd  %xmm3, %xmm2, %xmm2     /* both lanes = full sum               */

        cmpq    %rsi, %rax
        jge     .Lupdate                /* no scalar tail (m multiple of 4)    */

        .p2align 4
.Lscalar:                               /* tail of the dot product             */
        vmovsd  (%r8,%rax,8), %xmm3
        vmulsd  (%r10,%rax,8), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        addq    $1, %rax
        cmpq    %rsi, %rax
        jl      .Lscalar

.Lupdate:                               /* C[i][j] = beta*C[i][j] + alpha*d    */
        vmulsd  (%r9,%r11,8), %xmm1, %xmm3
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm3, %xmm3
        vmovsd  %xmm3, (%r9,%r11,8)

        leaq    (%r10,%rsi,8), %r10     /* next row of A for j                 */
        addq    $1, %r11
        cmpq    %rdx, %r11
        jle     .Linner                 /* j <= i                              */

        leaq    (%r9,%rdi,8), %r9       /* next row of C:  + 8*n               */
        leaq    (%r8,%rsi,8), %r8       /* next row of A:  + 8*m               */
        addq    $1, %rdx
        cmpq    %rdi, %rdx
        jl      .Louter

        vzeroupper
        popq    %rbx
        ret
        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
