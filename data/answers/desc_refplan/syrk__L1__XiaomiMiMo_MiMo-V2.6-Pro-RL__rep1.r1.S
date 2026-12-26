/*  void syrk(long n, long m, double alpha, double beta,
 *            double *C, const double *A)
 *
 *  C : n x n, row-major, only lower triangle (j <= i) updated
 *  A : n x m, row-major
 *
 *  C[i][j] = beta * C[i][j] + alpha * sum_k A[i][k] * A[j][k]
 *
 *  x86-64, System V AMD64 ABI, GNU assembler, AT&T syntax.
 *      %rdi = n, %rsi = m, %rdx = C, %rcx = A,
 *      %xmm0 = alpha, %xmm1 = beta
 */

        .text
        .globl  syrk
        .type   syrk, @function

syrk:
        pushq   %rbx

        movq    %rsi, %rbx
        andq    $-8, %rbx               /* rbx = m & -8 : elements in 8-wide loop */

        movq    %rdx, %r9               /* r9  -> row i of C                       */
        movq    %rcx, %r8               /* r8  -> row i of A                       */
        xorl    %edx, %edx              /* rdx = i = 0                             */

.Lrow:
        movq    %rcx, %r10              /* r10 -> row j of A (starts at row 0)     */
        xorl    %r11d, %r11d            /* r11 = j = 0                             */

.Lcol:
        /* ---- d = sum over k of A[i][k] * A[j][k] ---- */
        vxorpd  %ymm2, %ymm2, %ymm2     /* accumulator 1                           */
        vxorpd  %ymm4, %ymm4, %ymm4     /* accumulator 2                           */
        xorl    %eax, %eax              /* k = 0                                   */

        testq   %rbx, %rbx
        jz      .Lvec4

.Lvec8:
        vmovupd 0(%r8,%rax,8), %ymm3
        vmulpd  0(%r10,%rax,8), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2

        vmovupd 32(%r8,%rax,8), %ymm5
        vmulpd  32(%r10,%rax,8), %ymm5, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4

        addq    $8, %rax
        cmpq    %rbx, %rax
        jl      .Lvec8

.Lvec4:
        testq   $4, %rsi                /* one more vector of 4 elements?          */
        jz      .Lreduce

        vmovupd 0(%r8,%rax,8), %ymm3
        vmulpd  0(%r10,%rax,8), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        addq    $4, %rax

.Lreduce:
        vaddpd  %ymm4, %ymm2, %ymm2
        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2     /* lower lane: s0+s2 , s1+s3               */
        vunpckhpd %xmm2, %xmm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2     /* xmm2[0] = s0+s1+s2+s3                   */

        /* ---- scalar tail: remaining k < m ---- */
        cmpq    %rsi, %rax
        jge     .Ltaildone

.Ltail:
        vmovsd  (%r8,%rax,8), %xmm3
        vmulsd  (%r10,%rax,8), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        addq    $1, %rax
        cmpq    %rsi, %rax
        jl      .Ltail

.Ltaildone:
        /* ---- C[i][j] = beta * C[i][j] + alpha * d ---- */
        leaq    (%r9,%r11,8), %rax      /* &C[i][j]                                */
        vmulsd  %xmm0, %xmm2, %xmm2     /* alpha * d                               */
        vmovsd  (%rax), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3     /* beta * C[i][j]                          */
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%rax)

        /* ---- next column j ---- */
        leaq    (%r10,%rsi,8), %r10     /* -> row j+1 of A                         */
        addq    $1, %r11
        cmpq    %rdx, %r11
        jle     .Lcol                   /* continue while j <= i                   */

        /* ---- next row i ---- */
        leaq    (%r9,%rdi,8), %r9       /* -> row i+1 of C (row length n)          */
        leaq    (%r8,%rsi,8), %r8       /* -> row i+1 of A (row length m)          */
        addq    $1, %rdx
        cmpq    %rdi, %rdx
        jl      .Lrow

        vzeroupper
        popq    %rbx
        ret

        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
