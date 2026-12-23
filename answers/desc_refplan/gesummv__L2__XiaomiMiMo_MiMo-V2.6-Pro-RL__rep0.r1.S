/*  void gesummv(long n, double alpha, double beta,
 *                const double *A, const double *B,
 *                double *tmp, const double *x, double *y)
 *
 *  System V AMD64:
 *      rdi = n,  xmm0 = alpha,  xmm1 = beta,
 *      rsi = A,  rdx = B,  rcx = tmp,  r8 = x,  r9 = y
 *
 *  Computes  y = alpha*A*x + beta*B*x,  A,B stored row-major (n x n),
 *  tmp[i] = (A*x)[i].   Only caller-saved registers are used.
 */

    .text
    .globl gesummv
    .type  gesummv, @function

gesummv:
    movq    %rdi, %rax
    andq    $-4, %rax               /* columns handled by the vector loop */
    xorq    %r10, %r10              /* r10 = row index i */

.Lrow:
    vxorpd  %ymm2, %ymm2, %ymm2    /* accumulator for (A*x)[i] */
    vxorpd  %ymm3, %ymm3, %ymm3    /* accumulator for (B*x)[i] */
    xorq    %r11, %r11              /* r11 = column index j */

    testq   %rax, %rax
    je      .Lreduce

.Lvec:
    vmovupd (%rsi,%r11,8), %ymm4    /* A[i][j..j+3] */
    vmovupd (%r8,%r11,8), %ymm5     /* x[j..j+3]    */
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    vmovupd (%rdx,%r11,8), %ymm4    /* B[i][j..j+3] */
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    addq    $4, %r11
    cmpq    %rax, %r11
    jl      .Lvec

.Lreduce:
    /* horizontal sum of ymm2 -> xmm2[0] */
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    /* horizontal sum of ymm3 -> xmm3[0] */
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3

    movq    %rax, %r11              /* remaining scalar columns */
    cmpq    %rdi, %r11
    jge     .Ldone

.Lscalar:
    vmovsd  (%rsi,%r11,8), %xmm4    /* A[i][j] */
    vmulsd  (%r8,%r11,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  (%rdx,%r11,8), %xmm5    /* B[i][j] */
    vmulsd  (%r8,%r11,8), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lscalar

.Ldone:
    vmovsd  %xmm2, (%rcx,%r10,8)    /* tmp[i] = (A*x)[i] */
    vmulsd  %xmm0, %xmm2, %xmm4     /* alpha * (A*x)[i]  */
    vmulsd  %xmm1, %xmm3, %xmm5     /* beta  * (B*x)[i]  */
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9,%r10,8)     /* y[i] = alpha*(A*x)[i] + beta*(B*x)[i] */

    leaq    0(,%rdi,8), %r11        /* row stride 8*n */
    addq    %r11, %rsi              /* next row of A */
    addq    %r11, %rdx              /* next row of B */
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow

    vzeroupper
    ret

    .size gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
