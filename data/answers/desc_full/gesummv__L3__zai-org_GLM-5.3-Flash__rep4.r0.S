/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B, double *tmp,
 *              const double *x, double *y)
 *
 * Computes: y = alpha * (A * x) + beta * (B * x)
 *
 * A and B are n x n row-major matrices, x/y are length-n vectors.
 * tmp is unused here (the two scaled sums are accumulated per row
 * directly and combined into y[i]).
 *
 * System V AMD64 ABI (GNU as, AT&T syntax):
 *   %rdi = n        %rsi = A     %rdx = B     %rcx = tmp
 *   %r8  = x        %r9  = y
 *   %xmm0 = alpha   %xmm1 = beta
 *
 * Uses only AVX (256-bit) instructions, no AVX-512, no calls.
 */

    .text
    .globl  gesummv
    .type   gesummv, @function
    .align  16
gesummv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    vmovapd %xmm0, %xmm5          /* alpha (xmm0/xmm1 will be clobbered) */
    vmovapd %xmm1, %xmm6          /* beta  */

    movq    %rdi, %r10
    andq    $-4, %r10             /* r10 = n & ~3 : number of columns   */
                                  /* processed 4-at-a-time with AVX     */

    xorl    %ebx, %ebx            /* i = 0 */

.Lrow_loop:
    /* ---- compute row pointers A+i*n, B+i*n ---- */
    movq    %rbx, %rax
    imulq   %rdi, %rax            /* rax = i*n */
    leaq    (%rsi,%rax,8), %r12   /* r12 = &A[i*n]   (row i of A) */
    leaq    (%rdx,%rax,8), %r13   /* r13 = &B[i*n]   (row i of B) */

    /* ---- zero accumulators ---- */
    vxorpd  %ymm8,  %ymm8,  %ymm8   /* sumA vector lanes */
    vxorpd  %ymm9,  %ymm9,  %ymm9   /* sumB vector lanes */
    vpxor   %xmm10, %xmm10, %xmm10  /* sumA scalar tail  */
    vpxor   %xmm11, %xmm11, %xmm11  /* sumB scalar tail  */

    /* ---- 4-wide vector loop over columns ---- */
    xorl    %r14d, %r14d          /* j = 0 */
.Lvec_loop:
    cmpq    %r10, %r14
    jae     .Lscalar_loop

    vmovupd (%r12,%r14,8), %ymm0    /* A[i][j..j+3] */
    vmovupd (%r8, %r14,8), %ymm1    /* x[j..j+3]    */
    vmulpd  %ymm0, %ymm0, %ymm1
    vaddpd  %ymm8, %ymm8, %ymm0     /* sumA += A_row * x */

    vmovupd (%r13,%r14,8), %ymm0    /* B[i][j..j+3] */
    vmulpd  %ymm0, %ymm0, %ymm1
    vaddpd  %ymm9, %ymm9, %ymm0     /* sumB += B_row * x */

    addq    $4, %r14
    jmp     .Lvec_loop

    /* ---- scalar tail loop (0..3 remaining columns) ---- */
.Lscalar_loop:
    cmpq    %rdi, %r14
    jae     .Lreduce

    vmovsd  (%r12,%r14,8), %xmm0    /* A[i][j] */
    vmulsd  (%r8, %r14,8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm10, %xmm10

    vmovsd  (%r13,%r14,8), %xmm0    /* B[i][j] */
    vmulsd  (%r8, %r14,8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm11, %xmm11

    incq    %r14
    jmp     .Lscalar_loop

    /* ---- horizontal reduction of the accumulators ---- */
.Lreduce:
    vextractf128 $1, %ymm8, %xmm0   /* high 128 bits of sumA */
    vaddpd  %xmm0, %xmm8, %xmm0     /* pair up the four lanes    */
    vhaddpd %xmm0, %xmm0, %xmm0     /* xmm0 = full sumA          */
    vaddsd  %xmm10, %xmm0, %xmm0    /* add scalar tail           */

    vextractf128 $1, %ymm9, %xmm2
    vaddpd  %xmm2, %xmm9, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2     /* xmm2 = full sumB          */
    vaddsd  %xmm11, %xmm2, %xmm2

    /* ---- y[i] = alpha * sumA + beta * sumB ---- */
    vmovsd  %xmm5, %xmm3, %xmm3     /* xmm3 = alpha */
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm6, %xmm4, %xmm4     /* xmm4 = beta  */
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r9)
    addq    $8, %r9                 /* advance y */

    incq    %rbx
    cmpq    %rdi, %rbx
    jb      .Lrow_loop

    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
