/* gemver: x86-64 AT&T syntax, SSE2/AVX/AVX2 only (no FMA, no AVX-512)
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z);
 *
 * Arg mapping (System V):
 *   n   -> %rdi
 *   alpha -> %xmm0
 *   beta  -> %xmm1
 *   A   -> %rsi
 *   u1  -> %rdx
 *   v1  -> %rcx
 *   u2  -> %r8
 *   v2  -> %r9
 *   w   -> 16(%rbp)
 *   x   -> 24(%rbp)
 *   y   -> 32(%rbp)
 *   z   -> 40(%rbp)
 *
 * Computes:
 *   A = A + u1*v1^T + u2*v2^T
 *   x = x + beta * A^T * y + z
 *   w = w + alpha * A * x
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

    movq    16(%rbp), %r10          /* w */
    movq    24(%rbp), %r11          /* x */
    movq    32(%rbp), %r12          /* y */
    movq    40(%rbp), %r13          /* z */

    testq   %rdi, %rdi
    jle     .Ldone

/* ---------------------------------------------------------------- */
/* Phase 1:  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]                   */
/* ---------------------------------------------------------------- */
    xorq    %r14, %r14              /* i = 0 */
    movq    %rsi, %r15              /* row pointer = A */
.Lp1_i:
    vbroadcastsd (%rdx,%r14,8), %ymm2   /* u1[i] */
    vbroadcastsd (%r8,%r14,8), %ymm3    /* u2[i] */

    xorq    %rbx, %rbx              /* j = 0 */
    movq    %rdi, %rax
    andq    $-4, %rax               /* n & ~3 */
    testq   %rax, %rax
    jz      .Lp1_tail
.Lp1_j4:
    vmovupd (%rcx,%rbx,8), %ymm4        /* v1[j..j+3] */
    vmovupd (%r9,%rbx,8), %ymm5         /* v2[j..j+3] */
    vmulpd  %ymm2, %ymm4, %ymm4
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd (%r15,%rbx,8), %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6
    vmovupd %ymm6, (%r15,%rbx,8)
    addq    $4, %rbx
    cmpq    %rax, %rbx
    jb      .Lp1_j4
.Lp1_tail:
    cmpq    %rdi, %rbx
    jae     .Lp1_rowdone
.Lp1_j1:
    vmovsd  (%rcx,%rbx,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vmovsd  (%r9,%rbx,8), %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  (%r15,%rbx,8), %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vmovsd  %xmm6, (%r15,%rbx,8)
    incq    %rbx
    cmpq    %rdi, %rbx
    jb      .Lp1_j1
.Lp1_rowdone:
    leaq    (%r15,%rdi,8), %r15     /* next row */
    incq    %r14
    cmpq    %rdi, %r14
    jb      .Lp1_i

/* ---------------------------------------------------------------- */
/* Phase 2a:  x += z                                                */
/* ---------------------------------------------------------------- */
    xorq    %rbx, %rbx
    movq    %rdi, %rax
    andq    $-4, %rax
    testq   %rax, %rax
    jz      .Lp2a_tail
.Lp2a_4:
    vmovupd (%r11,%rbx,8), %ymm2
    vmovupd (%r13,%rbx,8), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rbx,8)
    addq    $4, %rbx
    cmpq    %rax, %rbx
    jb      .Lp2a_4
.Lp2a_tail:
    cmpq    %rdi, %rbx
    jae     .Lp2b
.Lp2a_1:
    vmovsd  (%r11,%rbx,8), %xmm2
    vmovsd  (%r13,%rbx,8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rbx,8)
    incq    %rbx
    cmpq    %rdi, %rbx
    jb      .Lp2a_1

/* ---------------------------------------------------------------- */
/* Phase 2b:  for each row j:  x[i] += (beta*y[j]) * A[j][i]        */
/* ---------------------------------------------------------------- */
.Lp2b:
    xorq    %r14, %r14              /* j = 0 */
    movq    %rsi, %r15              /* row pointer */
.Lp2b_j:
    vmovsd  (%r12,%r14,8), %xmm2    /* y[j] */
    vmulsd  %xmm1, %xmm2, %xmm2     /* beta*y[j] */
    vbroadcastsd %xmm2, %ymm2

    xorq    %rbx, %rbx
    movq    %rdi, %rax
    andq    $-4, %rax
    testq   %rax, %rax
    jz      .Lp2b_tail
.Lp2b_i4:
    vmovupd (%r15,%rbx,8), %ymm4        /* A[j][i..i+3] */
    vmulpd  %ymm2, %ymm4, %ymm4
    vmovupd (%r11,%rbx,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r11,%rbx,8)
    addq    $4, %rbx
    cmpq    %rax, %rbx
    jb      .Lp2b_i4
.Lp2b_tail:
    cmpq    %rdi, %rbx
    jae     .Lp2b_rowdone
.Lp2b_i1:
    vmovsd  (%r15,%rbx,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vmovsd  (%r11,%rbx,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r11,%rbx,8)
    incq    %rbx
    cmpq    %rdi, %rbx
    jb      .Lp2b_i1
.Lp2b_rowdone:
    leaq    (%r15,%rdi,8), %r15
    incq    %r14
    cmpq    %rdi, %r14
    jb      .Lp2b_j

/* ---------------------------------------------------------------- */
/* Phase 3:  w[i] += alpha * sum_j A[i][j]*x[j]                     */
/* ---------------------------------------------------------------- */
    xorq    %r14, %r14              /* i = 0 */
    movq    %rsi, %r15              /* row pointer */
.Lp3_i:
    vxorpd  %ymm2, %ymm2, %ymm2     /* acc0 */
    vxorpd  %ymm3, %ymm3, %ymm3     /* acc1 */
    xorq    %rbx, %rbx

    movq    %rdi, %rax
    andq    $-8, %rax
    testq   %rax, %rax
    jz      .Lp3_pre4
.Lp3_j8:
    vmovupd (%r15,%rbx,8), %ymm4
    vmovupd 32(%r15,%rbx,8), %ymm5
    vmovupd (%r11,%rbx,8), %ymm6
    vmovupd 32(%r11,%rbx,8), %ymm7
    vmulpd  %ymm6, %ymm4, %ymm4
    vmulpd  %ymm7, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm3, %ymm3
    addq    $8, %rbx
    cmpq    %rax, %rbx
    jb      .Lp3_j8
.Lp3_pre4:
    vaddpd  %ymm3, %ymm2, %ymm2
    movq    %rdi, %rax
    andq    $-4, %rax
    cmpq    %rax, %rbx
    jae     .Lp3_hsum
.Lp3_j4:
    vmovupd (%r15,%rbx,8), %ymm4
    vmovupd (%r11,%rbx,8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    addq    $4, %rbx
    cmpq    %rax, %rbx
    jb      .Lp3_j4
.Lp3_hsum:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2     /* scalar dot so far */

    cmpq    %rdi, %rbx
    jae     .Lp3_store
.Lp3_j1:
    vmovsd  (%r15,%rbx,8), %xmm4
    vmovsd  (%r11,%rbx,8), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    incq    %rbx
    cmpq    %rdi, %rbx
    jb      .Lp3_j1
.Lp3_store:
    vmulsd  %xmm0, %xmm2, %xmm2     /* alpha*dot */
    vmovsd  (%r10,%r14,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r10,%r14,8)

    leaq    (%r15,%rdi,8), %r15
    incq    %r14
    cmpq    %rdi, %r14
    jb      .Lp3_i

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
