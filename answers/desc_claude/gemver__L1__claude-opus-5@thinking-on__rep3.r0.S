/* gemver: x86-64 SysV, AVX/AVX2 (no FMA, no AVX-512)
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x,
 *             const double *y, const double *z)
 *
 * Argument locations:
 *   n     -> %rdi
 *   alpha -> %xmm0
 *   beta  -> %xmm1
 *   A     -> %rsi
 *   u1    -> %rdx
 *   v1    -> %rcx
 *   u2    -> %r8
 *   v2    -> %r9
 *   w     -> [rsp+8]  (at entry)
 *   x     -> [rsp+16]
 *   y     -> [rsp+24]
 *   z     -> [rsp+32]
 */

    .text
    .globl  gemver
    .type   gemver, @function
gemver:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $24, %rsp                /* [rsp]=alpha, [rsp+8]=beta */

    movq    80(%rsp), %r12           /* w */
    movq    88(%rsp), %r13           /* x */
    movq    96(%rsp), %r14           /* y */
    movq    104(%rsp), %r15          /* z */

    vmovsd  %xmm0, (%rsp)            /* save alpha */
    vmovsd  %xmm1, 8(%rsp)           /* save beta  */

    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %r10
    andq    $-4, %r10                /* r10 = n & ~3 : 4-wide trip count */

/* ---------------------------------------------------------------
 * Phase 1:  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
 * --------------------------------------------------------------- */
    xorq    %rbx, %rbx               /* i = 0 */
    movq    %rsi, %rax               /* rax = &A[i*n] */
.Lp1_row:
    vbroadcastsd (%rdx,%rbx,8), %ymm0        /* u1[i] */
    vbroadcastsd (%r8,%rbx,8), %ymm1         /* u2[i] */
    xorq    %rbp, %rbp                       /* j = 0 */
    testq   %r10, %r10
    je      .Lp1_tail
.Lp1_vec:
    vmulpd  (%rcx,%rbp,8), %ymm0, %ymm4      /* u1[i]*v1[j..] */
    vaddpd  (%rax,%rbp,8), %ymm4, %ymm4      /* + A[i][j..]    */
    vmulpd  (%r9,%rbp,8), %ymm1, %ymm5       /* u2[i]*v2[j..] */
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rax,%rbp,8)
    addq    $4, %rbp
    cmpq    %r10, %rbp
    jb      .Lp1_vec
.Lp1_tail:
    cmpq    %rdi, %rbp
    jae     .Lp1_next
.Lp1_sc:
    vmulsd  (%rcx,%rbp,8), %xmm0, %xmm4
    vaddsd  (%rax,%rbp,8), %xmm4, %xmm4
    vmulsd  (%r9,%rbp,8), %xmm1, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%rax,%rbp,8)
    addq    $1, %rbp
    cmpq    %rdi, %rbp
    jb      .Lp1_sc
.Lp1_next:
    leaq    (%rax,%rdi,8), %rax
    addq    $1, %rbx
    cmpq    %rdi, %rbx
    jb      .Lp1_row

/* ---------------------------------------------------------------
 * Phase 2:  x += beta * A^T * y
 *   for j: t = beta*y[j];  for i: x[i] += t * A[j][i]
 * --------------------------------------------------------------- */
    vbroadcastsd 8(%rsp), %ymm7              /* beta */
    xorq    %rbx, %rbx                       /* j = 0 */
    movq    %rsi, %rax                       /* &A[j*n] */
.Lp2_row:
    vbroadcastsd (%r14,%rbx,8), %ymm0        /* y[j] */
    vmulpd  %ymm7, %ymm0, %ymm0              /* beta*y[j] */
    xorq    %rbp, %rbp
    testq   %r10, %r10
    je      .Lp2_tail
.Lp2_vec:
    vmulpd  (%rax,%rbp,8), %ymm0, %ymm1
    vaddpd  (%r13,%rbp,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rbp,8)
    addq    $4, %rbp
    cmpq    %r10, %rbp
    jb      .Lp2_vec
.Lp2_tail:
    cmpq    %rdi, %rbp
    jae     .Lp2_next
.Lp2_sc:
    vmulsd  (%rax,%rbp,8), %xmm0, %xmm1
    vaddsd  (%r13,%rbp,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rbp,8)
    addq    $1, %rbp
    cmpq    %rdi, %rbp
    jb      .Lp2_sc
.Lp2_next:
    leaq    (%rax,%rdi,8), %rax
    addq    $1, %rbx
    cmpq    %rdi, %rbx
    jb      .Lp2_row

/* ---------------------------------------------------------------
 * Phase 3:  x[i] += z[i]
 * --------------------------------------------------------------- */
    xorq    %rbp, %rbp
    testq   %r10, %r10
    je      .Lp3_tail
.Lp3_vec:
    vmovupd (%r13,%rbp,8), %ymm0
    vaddpd  (%r15,%rbp,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rbp,8)
    addq    $4, %rbp
    cmpq    %r10, %rbp
    jb      .Lp3_vec
.Lp3_tail:
    cmpq    %rdi, %rbp
    jae     .Lp4
.Lp3_sc:
    vmovsd  (%r13,%rbp,8), %xmm0
    vaddsd  (%r15,%rbp,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rbp,8)
    addq    $1, %rbp
    cmpq    %rdi, %rbp
    jb      .Lp3_sc

/* ---------------------------------------------------------------
 * Phase 4:  w[i] += alpha * sum_j A[i][j]*x[j]
 * --------------------------------------------------------------- */
.Lp4:
    movq    %rdi, %r11
    andq    $-16, %r11               /* 16-wide trip count */
    xorq    %rbx, %rbx               /* i = 0 */
    movq    %rsi, %rax               /* &A[i*n] */
.Lp4_row:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    xorq    %rbp, %rbp
    testq   %r11, %r11
    je      .Lp4_red
.Lp4_v16:
    vmovupd (%rax,%rbp,8), %ymm4
    vmulpd  (%r13,%rbp,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd 32(%rax,%rbp,8), %ymm5
    vmulpd  32(%r13,%rbp,8), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1

    vmovupd 64(%rax,%rbp,8), %ymm6
    vmulpd  64(%r13,%rbp,8), %ymm6, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2

    vmovupd 96(%rax,%rbp,8), %ymm4
    vmulpd  96(%r13,%rbp,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    addq    $16, %rbp
    cmpq    %r11, %rbp
    jb      .Lp4_v16
.Lp4_red:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    cmpq    %r10, %rbp
    jae     .Lp4_hsum
.Lp4_v4:
    vmovupd (%rax,%rbp,8), %ymm4
    vmulpd  (%r13,%rbp,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $4, %rbp
    cmpq    %r10, %rbp
    jb      .Lp4_v4
.Lp4_hsum:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    cmpq    %rdi, %rbp
    jae     .Lp4_fin
.Lp4_sc:
    vmovsd  (%rax,%rbp,8), %xmm4
    vmulsd  (%r13,%rbp,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    addq    $1, %rbp
    cmpq    %rdi, %rbp
    jb      .Lp4_sc
.Lp4_fin:
    vmulsd  (%rsp), %xmm0, %xmm0             /* * alpha */
    vaddsd  (%r12,%rbx,8), %xmm0, %xmm0      /* + w[i]  */
    vmovsd  %xmm0, (%r12,%rbx,8)
    leaq    (%rax,%rdi,8), %rax
    addq    $1, %rbx
    cmpq    %rdi, %rbx
    jb      .Lp4_row

.Ldone:
    vzeroupper
    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
