/* gemver: x86-64 AVX/AVX2 implementation (no FMA, no AVX-512)
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x,
 *             const double *y, const double *z)
 *
 *   rdi  = n
 *   xmm0 = alpha
 *   xmm1 = beta
 *   rsi  = A
 *   rdx  = u1
 *   rcx  = v1
 *   r8   = u2
 *   r9   = v2
 *   16(%rbp) = w
 *   24(%rbp) = x
 *   32(%rbp) = y
 *   40(%rbp) = z
 */

    .text
    .globl  gemver
    .type   gemver, @function
gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %r15                  /* n */
    movq    %r15, %rbx
    andq    $-4, %rbx                   /* n & ~3 : vector trip count */

/* =============== Pass 1: A += u1*v1^T + u2*v2^T =============== */
    movq    %rsi, %r10                  /* A row pointer */
    xorq    %r11, %r11                  /* i = 0 */
.Lp1_row:
    vbroadcastsd (%rdx,%r11,8), %ymm2   /* u1[i] */
    vbroadcastsd (%r8,%r11,8), %ymm3    /* u2[i] */

    xorq    %rax, %rax                  /* j = 0 */
    testq   %rbx, %rbx
    je      .Lp1_tail
.Lp1_vec:
    vmulpd  (%rcx,%rax,8), %ymm2, %ymm4     /* u1[i]*v1[j..] */
    vmulpd  (%r9,%rax,8), %ymm3, %ymm5      /* u2[i]*v2[j..] */
    vaddpd  %ymm5, %ymm4, %ymm4
    vaddpd  (%r10,%rax,8), %ymm4, %ymm4     /* + A[i][j..] */
    vmovupd %ymm4, (%r10,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jb      .Lp1_vec
.Lp1_tail:
    cmpq    %r15, %rax
    jae     .Lp1_next
.Lp1_tail_loop:
    vmulsd  (%rcx,%rax,8), %xmm2, %xmm4
    vmulsd  (%r9,%rax,8), %xmm3, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vaddsd  (%r10,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r10,%rax,8)
    incq    %rax
    cmpq    %r15, %rax
    jb      .Lp1_tail_loop
.Lp1_next:
    leaq    (%r10,%r15,8), %r10         /* advance one row */
    incq    %r11
    cmpq    %r15, %r11
    jb      .Lp1_row

/* =============== Pass 2: x += beta * A^T * y + z ===============
 * x[j] += beta*sum_i A[i][j]*y[i] + z[j]
 * Done row-wise:  for each i: x[j] += (beta*y[i]) * A[i][j]
 * then one final pass adding z.
 */
    movq    24(%rbp), %r12              /* x */
    movq    32(%rbp), %r13              /* y */
    movq    40(%rbp), %r14              /* z */

    movq    %rsi, %r10
    xorq    %r11, %r11
.Lp2_row:
    vmulsd  (%r13,%r11,8), %xmm1, %xmm2     /* beta*y[i] */
    vbroadcastsd %xmm2, %ymm2

    xorq    %rax, %rax
    testq   %rbx, %rbx
    je      .Lp2_tail
.Lp2_vec:
    vmulpd  (%r10,%rax,8), %ymm2, %ymm4
    vaddpd  (%r12,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r12,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jb      .Lp2_vec
.Lp2_tail:
    cmpq    %r15, %rax
    jae     .Lp2_next
.Lp2_tail_loop:
    vmulsd  (%r10,%rax,8), %xmm2, %xmm4
    vaddsd  (%r12,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r12,%rax,8)
    incq    %rax
    cmpq    %r15, %rax
    jb      .Lp2_tail_loop
.Lp2_next:
    leaq    (%r10,%r15,8), %r10
    incq    %r11
    cmpq    %r15, %r11
    jb      .Lp2_row

/* ---- x += z ---- */
    xorq    %rax, %rax
    testq   %rbx, %rbx
    je      .Lpz_tail
.Lpz_vec:
    vmovupd (%r12,%rax,8), %ymm4
    vaddpd  (%r14,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r12,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jb      .Lpz_vec
.Lpz_tail:
    cmpq    %r15, %rax
    jae     .Lp3_init
.Lpz_tail_loop:
    vmovsd  (%r12,%rax,8), %xmm4
    vaddsd  (%r14,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r12,%rax,8)
    incq    %rax
    cmpq    %r15, %rax
    jb      .Lpz_tail_loop

/* =============== Pass 3: w += alpha * A * x =============== */
.Lp3_init:
    movq    16(%rbp), %r13              /* w */
    movq    %rsi, %r10
    xorq    %r11, %r11
.Lp3_row:
    vxorpd  %ymm6, %ymm6, %ymm6         /* vector accumulator */
    vxorpd  %xmm7, %xmm7, %xmm7         /* scalar accumulator */

    xorq    %rax, %rax
    testq   %rbx, %rbx
    je      .Lp3_tail
.Lp3_vec:
    vmovupd (%r10,%rax,8), %ymm4
    vmulpd  (%r12,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm6, %ymm6
    addq    $4, %rax
    cmpq    %rbx, %rax
    jb      .Lp3_vec
.Lp3_tail:
    cmpq    %r15, %rax
    jae     .Lp3_reduce
.Lp3_tail_loop:
    vmovsd  (%r10,%rax,8), %xmm4
    vmulsd  (%r12,%rax,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm7, %xmm7
    incq    %rax
    cmpq    %r15, %rax
    jb      .Lp3_tail_loop
.Lp3_reduce:
    vextractf128 $1, %ymm6, %xmm4
    vaddpd  %xmm4, %xmm6, %xmm4         /* 2 partial sums */
    vunpckhpd %xmm4, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm7, %xmm4, %xmm4         /* full dot product */

    vmulsd  %xmm0, %xmm4, %xmm4         /* alpha*dot */
    vaddsd  (%r13,%r11,8), %xmm4, %xmm4 /* + w[i] */
    vmovsd  %xmm4, (%r13,%r11,8)

    leaq    (%r10,%r15,8), %r10
    incq    %r11
    cmpq    %r15, %r11
    jb      .Lp3_row

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
