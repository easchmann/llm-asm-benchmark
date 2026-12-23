/*
 *  void syrk(long n, long m, double alpha, double beta,
 *            double *C, const double *A);
 *
 *  C : n x n matrix, row-major (in / out),  A : n x m matrix, row-major.
 *
 *  For every 0 <= i < n and 0 <= j <= i:
 *      C[i][j] = beta * C[i][j] + alpha * sum_{k=0}^{m-1} A[i][k] * A[j][k]
 *  Elements with j > i are never touched.
 *
 *  System V AMD64 ABI:
 *      rdi = n,  rsi = m,  xmm0 = alpha,  xmm1 = beta,  rdx = C,  rcx = A
 *
 *  Implementation notes:
 *    - the k-summation is vectorised with AVX (256 bit, 4 doubles),
 *      unrolled twice (8 doubles per iteration), two accumulators;
 *    - at most 7 scalar iterations are left over;
 *    - horizontal reduction of the accumulators produces the dot product;
 *    - no external calls, no AVX-512, only SSE2 / AVX / AVX2 instructions.
 *
 *  Register usage:
 *      r12 = base of A,  r13 = base of C
 *      r14 = 8*n (C row stride, bytes),  r15 = 8*m (A row stride, bytes)
 *      r10 = n,  r11 = m,  rbx = i,  rax = inner counter
 *      rsi = &A[i][0],  rdi = &C[i][0],  r8 = &A[j][0],  r9 = &C[i][j]
 *      xmm4 = alpha,  xmm5 = beta   (untouched by the dot product)
 */

        .text
        .p2align 4
        .globl  syrk
        .type   syrk, @function
syrk:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        vmovapd %xmm0, %xmm4                /* alpha                     */
        vmovapd %xmm1, %xmm5                /* beta                      */

        movq    %rcx, %r12                  /* r12 = A                   */
        movq    %rdx, %r13                  /* r13 = C                   */
        leaq    (,%rdi,8), %r14             /* r14 = 8*n : C row bytes   */
        leaq    (,%rsi,8), %r15             /* r15 = 8*m : A row bytes   */
        movq    %rdi, %r10                  /* r10 = n                   */
        movq    %rsi, %r11                  /* r11 = m                   */

        xorl    %ebx, %ebx                  /* i = 0                     */
        movq    %r13, %rdi                  /* rdi = &C[i][0]            */
        movq    %r12, %rsi                  /* rsi = &A[i][0]            */

        .p2align 4
.Louter:
        cmpq    %r10, %rbx                  /* i < n ?                   */
        jae     .Ldone

        leaq    1(%rbx), %rax               /* inner iteration count     */
        movq    %r12, %r8                   /* r8  = &A[j][0]            */
        movq    %rdi, %r9                   /* r9  = &C[i][j]            */

        .p2align 4
.Linner:
        /* -------- dot := sum_k A[i][k] * A[j][k] -------- */
        vxorpd  %ymm2, %ymm2, %ymm2         /* acc 0                     */
        vxorpd  %ymm3, %ymm3, %ymm3         /* acc 1                     */
        vxorpd  %ymm10, %ymm10, %ymm10      /* scalar tail accumulator   */
        xorl    %edx, %edx                  /* k = 0                     */
        movq    %r11, %rcx
        cmpq    $8, %rcx
        jb      .Ltail                      /* m < 8 -> scalar only      */
        subq    $8, %rcx                    /* rcx = m-8, last start idx */

        .p2align 4
.Lvec:
        vmovupd (%rsi,%rdx,8), %ymm0
        vmovupd (%r8,%rdx,8), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm2, %ymm2
        vmovupd 32(%rsi,%rdx,8), %ymm0
        vmovupd 32(%r8,%rdx,8), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm3, %ymm3
        addq    $8, %rdx
        cmpq    %rcx, %rdx
        jbe     .Lvec

.Ltail:
        cmpq    %r11, %rdx                  /* k < m ?                   */
        jae     .Lsum
        vmovsd  (%rsi,%rdx,8), %xmm0
        vmovsd  (%r8,%rdx,8), %xmm1
        vmulsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm0, %xmm10, %xmm10
        addq    $1, %rdx
        jmp     .Ltail

.Lsum:
        /* horizontal reduction of the two accumulators + tail */
        vaddpd  %ymm3, %ymm2, %ymm2         /* 4 partial sums            */
        vextractf128 $1, %ymm2, %xmm3       /* upper pair of partials    */
        vaddpd  %xmm3, %xmm2, %xmm2         /* 2 partial sums            */
        vaddsd  %xmm10, %xmm2, %xmm2        /* add scalar tail sum       */
        vunpckhpd %xmm2, %xmm2, %xmm3       /* second partial            */
        vaddsd  %xmm3, %xmm2, %xmm2         /* dot in xmm2[0]            */

        /* -------- C[i][j] = beta*C[i][j] + alpha*dot -------- */
        vmovsd  (%r9), %xmm3
        vmulsd  %xmm5, %xmm3, %xmm3         /* beta * C[i][j]            */
        vmulsd  %xmm4, %xmm2, %xmm2         /* alpha * dot               */
        vaddsd  %xmm2, %xmm3, %xmm3
        vmovsd  %xmm3, (%r9)

        /* next column / next row of the block ------------------------- */
        addq    %r15, %r8                   /* A[j] += row stride        */
        addq    $8, %r9                     /* &C[i][j+1]                */
        subq    $1, %rax
        jnz     .Linner

        addq    %r14, %rdi                  /* &C[i+1][0]                */
        addq    %r15, %rsi                  /* &A[i+1][0]                */
        addq    $1, %rbx                    /* i++                       */
        jmp     .Louter

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
