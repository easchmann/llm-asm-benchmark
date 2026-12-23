    .text
    .globl  gesummv
    .type   gesummv, @function

/*
 *  void gesummv(long n, double alpha, double beta,
 *               const double *A, const double *B,
 *               double *tmp, const double *x, double *y)
 *
 *  rdi = n
 *  xmm0 = alpha
 *  xmm1 = beta
 *  rsi = A
 *  rdx = B
 *  rcx = tmp
 *  r8  = x
 *  r9  = y
 */

gesummv:
    pushq   %rbx

    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %r11
    shlq    $3, %r11            /* row stride in bytes = n*8 */
    xorq    %r10, %r10          /* i = 0 */

.Lrow:
    /* clear accumulators */
    vxorpd  %xmm2,  %xmm2,  %xmm2      /* A acc 0 (ymm) */
    vxorpd  %xmm3,  %xmm3,  %xmm3      /* A acc 1 (ymm) */
    vxorpd  %xmm4,  %xmm4,  %xmm4      /* B acc 0 (ymm) */
    vxorpd  %xmm5,  %xmm5,  %xmm5      /* B acc 1 (ymm) */
    vxorpd  %xmm10, %xmm10, %xmm10     /* A scalar acc */
    vxorpd  %xmm11, %xmm11, %xmm11     /* B scalar acc */

    xorq    %rax, %rax                 /* j = 0 */

    /* ---- 8 doubles per iteration ---- */
    movq    %rdi, %rbx
    andq    $-8, %rbx
    cmpq    %rbx, %rax
    jge     .Lchk4

.Lloop8:
    vmovupd (%r8,%rax,8),    %ymm6
    vmovupd 32(%r8,%rax,8),  %ymm7

    vmulpd  (%rsi,%rax,8),   %ymm6, %ymm8
    vaddpd  %ymm8, %ymm2, %ymm2
    vmulpd  32(%rsi,%rax,8), %ymm7, %ymm9
    vaddpd  %ymm9, %ymm3, %ymm3

    vmulpd  (%rdx,%rax,8),   %ymm6, %ymm8
    vaddpd  %ymm8, %ymm4, %ymm4
    vmulpd  32(%rdx,%rax,8), %ymm7, %ymm9
    vaddpd  %ymm9, %ymm5, %ymm5

    addq    $8, %rax
    cmpq    %rbx, %rax
    jl      .Lloop8

.Lchk4:
    /* ---- 4 doubles per iteration ---- */
    movq    %rdi, %rbx
    andq    $-4, %rbx
    cmpq    %rbx, %rax
    jge     .Lchk1

.Lloop4:
    vmovupd (%r8,%rax,8),  %ymm6
    vmulpd  (%rsi,%rax,8), %ymm6, %ymm8
    vaddpd  %ymm8, %ymm2, %ymm2
    vmulpd  (%rdx,%rax,8), %ymm6, %ymm9
    vaddpd  %ymm9, %ymm4, %ymm4
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .Lloop4

.Lchk1:
    /* ---- scalar remainder ---- */
    cmpq    %rdi, %rax
    jge     .Lreduce

.Lloop1:
    vmovsd  (%r8,%rax,8),  %xmm6
    vmulsd  (%rsi,%rax,8), %xmm6, %xmm8
    vaddsd  %xmm8, %xmm10, %xmm10
    vmulsd  (%rdx,%rax,8), %xmm6, %xmm9
    vaddsd  %xmm9, %xmm11, %xmm11
    addq    $1, %rax
    cmpq    %rdi, %rax
    jl      .Lloop1

.Lreduce:
    /* horizontal reduction of A accumulators */
    vaddpd  %ymm3, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm6
    vaddpd  %xmm6, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vaddsd  %xmm10, %xmm2, %xmm2        /* xmm2 = dot(A[i],x) */

    /* horizontal reduction of B accumulators */
    vaddpd  %ymm5, %ymm4, %ymm4
    vextractf128 $1, %ymm4, %xmm7
    vaddpd  %xmm7, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vaddsd  %xmm11, %xmm4, %xmm4        /* xmm4 = dot(B[i],x) */

    vmovsd  %xmm2, (%rcx,%r10,8)        /* tmp[i] */

    vmulsd  %xmm0, %xmm2, %xmm2         /* alpha * tmp[i] */
    vmulsd  %xmm1, %xmm4, %xmm4         /* beta  * dotB   */
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r10,8)         /* y[i] */

    addq    %r11, %rsi                  /* next row of A */
    addq    %r11, %rdx                  /* next row of B */
    addq    $1, %r10
    cmpq    %rdi, %r10
    jl      .Lrow

.Ldone:
    vzeroupper
    popq    %rbx
    ret

    .size   gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
