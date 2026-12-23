/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B, double *tmp,
 *              const double *x, double *y)
 *
 * Computes: y = alpha * (A * x) + beta * (B * x)
 *
 * A and B are n x n row-major matrices; x/y are length-n vectors.
 * tmp is not needed: each row's two partial sums are reduced and
 * combined directly into y[i].  (tmp is legal scratch space; not
 * using it is fine.)
 *
 * System V AMD64 ABI (GNU as, AT&T syntax):
 *   %rdi = n        %rsi = A     %rdx = B     %rcx = tmp
 *   %r8  = x        %r9  = y
 *   %xmm0 = alpha   %xmm1 = beta
 *
 * Uses AVX (256-bit) instructions only, no AVX-512, no calls.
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

    vmovapd %xmm0, %xmm4          /* xmm4 = alpha (xmm0 is scratch) */
    vmovapd %xmm1, %xmm5          /* xmm5 = beta  (xmm1 is scratch) */

    movq    %rdi, %r10
    andq    $-4, %r10             /* r10 = n & ~3 : columns handled
                                     4-at-a-time with AVX          */

    xorl    %ebx, %ebx            /* i = 0 */

.Lrow_loop:
    /* ---- row pointers A+i*n, B+i*n ---- */
    movq    %rbx, %rax
    imulq   %rdi, %rax            /* rax = i*n */
    leaq    (%rsi,%rax,8), %r12   /* r12 = &A[i*n] */
    leaq    (%rdx,%rax,8), %r13   /* r13 = &B[i*n] */

    /* ---- zero accumulators ---- */
    vxorpd  %ymm8,  %ymm8,  %ymm8   /* A-side vector accumulator */
    vxorpd  %ymm9,  %ymm9,  %ymm9   /* B-side vector accumulator */
    vpxor   %xmm10, %xmm10, %xmm10  /* A-side scalar tail accumulator */
    vpxor   %xmm11, %xmm11, %xmm11  /* B-side scalar tail accumulator */

    /* ---- 4-wide vector loop over columns ---- */
    xorl    %r14d, %r14d          /* j = 0 */
.Lvec_loop:
    cmpq    %r10, %r14
    jae     .Lscalar_loop

    vmovupd (%r12,%r14,8), %ymm2    /* ymm2 = A[i][j..j+3]   */
    vmovupd (%r8,%r14,8),  %ymm3    /* ymm3 = x[j..j+3]      */
    vmulpd  %ymm3, %ymm2, %ymm2     /* ymm2 = A[i][j..j+3]*x */
    vaddpd  %ymm2, %ymm8, %ymm8     /* sumA += product       */

    vmovupd (%r13,%r14,8), %ymm2    /* ymm2 = B[i][j..j+3]      */
    vmulpd  %ymm3, %ymm2, %ymm2     /* ymm2 = B[i][j..j+3]*x    */
    vaddpd  %ymm2, %ymm9, %ymm9     /* sumB += product          */

    addq    $4, %r14
    jmp     .Lvec_loop

    /* ---- scalar tail loop (0..3 remaining columns) ---- */
.Lscalar_loop:
    cmpq    %rdi, %r14
    jae     .Lreduce

    vmovsd  (%r12,%r14,8), %xmm0    /* xmm0 = A[i][j] */
    vmulsd  (%r8,%r14,8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm10, %xmm10   /* sumA_tail += A[i][j]*x[j] */

    vmovsd  (%r13,%r14,8), %xmm0    /* xmm0 = B[i][j] */
    vmulsd  (%r8,%r14,8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm11, %xmm11   /* sumB_tail += B[i][j]*x[j] */

    incq    %r14
    jmp     .Lscalar_loop

    /* ---- horizontal reduction of the vector accumulators ---- */
.Lreduce:
    /* low xmm lanes of ymm8 hold (s0, s1); extracted hold (s2, s3) */
    vextractf128 $1, %ymm8, %xmm0
    vaddpd  %xmm8, %xmm0, %xmm0     /* xmm0 = (s0+s2, s1+s3)    */
    vhaddpd %xmm0, %xmm0, %xmm0     /* xmm0[63:0] = full sumA   */

    vextractf128 $1, %ymm9, %xmm2
    vaddpd  %xmm9, %xmm2, %xmm2     /* xmm2 = (t0+t2, t1+t3)    */
    vhaddpd %xmm2, %xmm2, %xmm2     /* xmm2[63:0] = full sumB   */

    /* add scalar-tail sums */
    vaddsd  %xmm10, %xmm0, %xmm0    /* xmm0 = sumA              */
    vaddsd  %xmm11, %xmm2, %xmm2    /* xmm2 = sumB              */

    /* ---- y[i] = alpha * sumA + beta * sumB ---- */
    vmulsd  %xmm0, %xmm4, %xmm3     /* xmm3 = alpha * sumA */
    vmulsd  %xmm2, %xmm5, %xmm6     /* xmm6 = beta  * sumB */
    vaddsd  %xmm6, %xmm3, %xmm3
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
