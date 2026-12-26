/* gemver: x86-64 AVX/FMA-free (AVX only) implementation
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x,
 *             const double *y, const double *z)
 *
 * Argument registers:
 *   rdi = n
 *   xmm0 = alpha
 *   xmm1 = beta
 *   rsi = A
 *   rdx = u1
 *   rcx = v1
 *   r8  = u2
 *   r9  = v2
 *   8(rsp)  = w
 *   16(rsp) = x
 *   24(rsp) = y
 *   32(rsp) = z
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

    /* stack args (relative to rbp: 0=saved rbp, 8=ret addr, 16=first stack arg) */
    movq    16(%rbp), %r10          /* w */
    movq    24(%rbp), %r11          /* x */
    movq    32(%rbp), %r12          /* y */
    movq    40(%rbp), %r13          /* z */

    movq    %rdi, %r14              /* n */
    testq   %r14, %r14
    jle     .Ldone

    /* keep alpha, beta broadcast in ymm14/ymm15 */
    vbroadcastsd %xmm0, %ymm14      /* alpha */
    vbroadcastsd %xmm1, %ymm15      /* beta  */

    /* Save pointers we need across phases in stack slots to free registers. */
    subq    $96, %rsp
    movq    %rsi, -0x08(%rbp)       /* unused placeholder (A base) */
    movq    %rsi, 0(%rsp)           /* A */
    movq    %rdx, 8(%rsp)           /* u1 */
    movq    %rcx, 16(%rsp)          /* v1 */
    movq    %r8,  24(%rsp)          /* u2 */
    movq    %r9,  32(%rsp)          /* v2 */
    movq    %r10, 40(%rsp)          /* w */
    movq    %r11, 48(%rsp)          /* x */
    movq    %r12, 56(%rsp)          /* y */
    movq    %r13, 64(%rsp)          /* z */
    movq    %r14, 72(%rsp)          /* n */

    movq    %r14, %rax
    shlq    $3, %rax
    movq    %rax, 80(%rsp)          /* n*8 = row stride in bytes */

/* ======================================================================
 * Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
 * ====================================================================== */

    xorq    %rbx, %rbx              /* i = 0 */
    movq    0(%rsp), %rsi           /* row pointer = A */

.Lp1_row:
    /* broadcast u1[i], u2[i] */
    movq    8(%rsp), %rax
    vbroadcastsd (%rax,%rbx,8), %ymm0        /* u1[i] */
    movq    24(%rsp), %rax
    vbroadcastsd (%rax,%rbx,8), %ymm1        /* u2[i] */

    movq    16(%rsp), %rcx          /* v1 */
    movq    32(%rsp), %r8           /* v2 */

    xorq    %rdx, %rdx              /* j = 0 */
    movq    %r14, %r9
    andq    $-8, %r9                /* n & ~7 */
    jz      .Lp1_tail4_pre

.Lp1_j8:
    vmovupd (%rcx,%rdx,8), %ymm2
    vmovupd 32(%rcx,%rdx,8), %ymm3
    vmovupd (%r8,%rdx,8), %ymm4
    vmovupd 32(%r8,%rdx,8), %ymm5

    vmulpd  %ymm0, %ymm2, %ymm2     /* u1[i]*v1[j..] */
    vmulpd  %ymm0, %ymm3, %ymm3
    vmulpd  %ymm1, %ymm4, %ymm4     /* u2[i]*v2[j..] */
    vmulpd  %ymm1, %ymm5, %ymm5

    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm3, %ymm3

    vmovupd (%rsi,%rdx,8), %ymm6
    vmovupd 32(%rsi,%rdx,8), %ymm7
    vaddpd  %ymm2, %ymm6, %ymm6
    vaddpd  %ymm3, %ymm7, %ymm7
    vmovupd %ymm6, (%rsi,%rdx,8)
    vmovupd %ymm7, 32(%rsi,%rdx,8)

    addq    $8, %rdx
    cmpq    %r9, %rdx
    jb      .Lp1_j8

.Lp1_tail4_pre:
    movq    %r14, %r9
    andq    $-4, %r9
    cmpq    %r9, %rdx
    jae     .Lp1_tail1_pre

.Lp1_j4:
    vmovupd (%rcx,%rdx,8), %ymm2
    vmovupd (%r8,%rdx,8), %ymm4
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    vmovupd (%rsi,%rdx,8), %ymm6
    vaddpd  %ymm2, %ymm6, %ymm6
    vmovupd %ymm6, (%rsi,%rdx,8)
    addq    $4, %rdx
    cmpq    %r9, %rdx
    jb      .Lp1_j4

.Lp1_tail1_pre:
    cmpq    %r14, %rdx
    jae     .Lp1_row_next

.Lp1_j1:
    vmovsd  (%rcx,%rdx,8), %xmm2
    vmovsd  (%r8,%rdx,8), %xmm4
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  (%rsi,%rdx,8), %xmm6
    vaddsd  %xmm2, %xmm6, %xmm6
    vmovsd  %xmm6, (%rsi,%rdx,8)
    incq    %rdx
    cmpq    %r14, %rdx
    jb      .Lp1_j1

.Lp1_row_next:
    addq    80(%rsp), %rsi          /* row += n*8 */
    incq    %rbx
    cmpq    %r14, %rbx
    jb      .Lp1_row

/* ======================================================================
 * Phase 2: x[j] += beta * sum_i A[i][j]*y[i];  then x[j] += z[j]
 *
 * Accumulate column-sums by streaming rows (good locality):
 *   for i: t = beta*y[i]; for j: x[j] += t * A[i][j]
 * This is mathematically beta*sum_i A[i][j]*y[i] added to x.
 * ====================================================================== */

    xorq    %rbx, %rbx              /* i = 0 */
    movq    0(%rsp), %rsi           /* row pointer = A */
    movq    48(%rsp), %r11          /* x */
    movq    56(%rsp), %r12          /* y */

.Lp2_row:
    vbroadcastsd (%r12,%rbx,8), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0    /* t = beta*y[i] */

    xorq    %rdx, %rdx
    movq    %r14, %r9
    andq    $-8, %r9
    jz      .Lp2_tail4_pre

.Lp2_j8:
    vmovupd (%rsi,%rdx,8), %ymm2
    vmovupd 32(%rsi,%rdx,8), %ymm3
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd (%r11,%rdx,8), %ymm4
    vmovupd 32(%r11,%rdx,8), %ymm5
    vaddpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm3, %ymm5, %ymm5
    vmovupd %ymm4, (%r11,%rdx,8)
    vmovupd %ymm5, 32(%r11,%rdx,8)
    addq    $8, %rdx
    cmpq    %r9, %rdx
    jb      .Lp2_j8

.Lp2_tail4_pre:
    movq    %r14, %r9
    andq    $-4, %r9
    cmpq    %r9, %rdx
    jae     .Lp2_tail1_pre

.Lp2_j4:
    vmovupd (%rsi,%rdx,8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vmovupd (%r11,%rdx,8), %ymm4
    vaddpd  %ymm2, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rdx,8)
    addq    $4, %rdx
    cmpq    %r9, %rdx
    jb      .Lp2_j4

.Lp2_tail1_pre:
    cmpq    %r14, %rdx
    jae     .Lp2_row_next

.Lp2_j1:
    vmovsd  (%rsi,%rdx,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  (%r11,%rdx,8), %xmm4
    vaddsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rdx,8)
    incq    %rdx
    cmpq    %r14, %rdx
    jb      .Lp2_j1

.Lp2_row_next:
    addq    80(%rsp), %rsi
    incq    %rbx
    cmpq    %r14, %rbx
    jb      .Lp2_row

/* ---- x[j] += z[j] ---- */
    movq    64(%rsp), %r13          /* z */
    xorq    %rdx, %rdx
    movq    %r14, %r9
    andq    $-4, %r9
    jz      .Lp2z_tail

.Lp2z_4:
    vmovupd (%r11,%rdx,8), %ymm0
    vmovupd (%r13,%rdx,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rdx,8)
    addq    $4, %rdx
    cmpq    %r9, %rdx
    jb      .Lp2z_4

.Lp2z_tail:
    cmpq    %r14, %rdx
    jae     .Lphase3

.Lp2z_1:
    vmovsd  (%r11,%rdx,8), %xmm0
    vaddsd  (%r13,%rdx,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rdx,8)
    incq    %rdx
    cmpq    %r14, %rdx
    jb      .Lp2z_1

/* ======================================================================
 * Phase 3: w[i] += alpha * sum_j A[i][j]*x[j]
 * ====================================================================== */
.Lphase3:
    xorq    %rbx, %rbx              /* i = 0 */
    movq    0(%rsp), %rsi           /* row pointer */
    movq    40(%rsp), %r10          /* w */
    movq    48(%rsp), %r11          /* x */

.Lp3_row:
    vxorpd  %ymm8, %ymm8, %ymm8     /* acc0 */
    vxorpd  %ymm9, %ymm9, %ymm9     /* acc1 */

    xorq    %rdx, %rdx
    movq    %r14, %r9
    andq    $-8, %r9
    jz      .Lp3_tail4_pre

.Lp3_j8:
    vmovupd (%rsi,%rdx,8), %ymm2
    vmovupd 32(%rsi,%rdx,8), %ymm3
    vmulpd  (%r11,%rdx,8), %ymm2, %ymm2
    vmulpd  32(%r11,%rdx,8), %ymm3, %ymm3
    vaddpd  %ymm2, %ymm8, %ymm8
    vaddpd  %ymm3, %ymm9, %ymm9
    addq    $8, %rdx
    cmpq    %r9, %rdx
    jb      .Lp3_j8

.Lp3_tail4_pre:
    vaddpd  %ymm9, %ymm8, %ymm8

    movq    %r14, %r9
    andq    $-4, %r9
    cmpq    %r9, %rdx
    jae     .Lp3_reduce

.Lp3_j4:
    vmovupd (%rsi,%rdx,8), %ymm2
    vmulpd  (%r11,%rdx,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm8, %ymm8
    addq    $4, %rdx
    cmpq    %r9, %rdx
    jb      .Lp3_j4

.Lp3_reduce:
    /* horizontal sum of ymm8 -> xmm0 */
    vextractf128 $1, %ymm8, %xmm1
    vaddpd  %xmm1, %xmm8, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    cmpq    %r14, %rdx
    jae     .Lp3_store

.Lp3_j1:
    vmovsd  (%rsi,%rdx,8), %xmm2
    vmulsd  (%r11,%rdx,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %rdx
    cmpq    %r14, %rdx
    jb      .Lp3_j1

.Lp3_store:
    vmulsd  %xmm14, %xmm0, %xmm0    /* * alpha */
    vaddsd  (%r10,%rbx,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%rbx,8)

    addq    80(%rsp), %rsi
    incq    %rbx
    cmpq    %r14, %rbx
    jb      .Lp3_row

    addq    $96, %rsp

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
