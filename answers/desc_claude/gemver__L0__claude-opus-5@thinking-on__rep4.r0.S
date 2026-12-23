/* gemver: x86-64 AT&T syntax, AVX/AVX2 (no AVX-512, no FMA)
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 * Register/arg mapping (System V):
 *   rdi = n
 *   xmm0 = alpha, xmm1 = beta
 *   rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
 *   16(%rbp) = w, 24(%rbp) = x, 32(%rbp) = y, 40(%rbp) = z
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
    jle     .Lret

    movq    16(%rbp), %r10          /* w */
    movq    24(%rbp), %r11          /* x */
    movq    32(%rbp), %r12          /* y */
    movq    40(%rbp), %r13          /* z */

    vbroadcastsd %xmm0, %ymm15      /* alpha */
    vbroadcastsd %xmm1, %ymm14      /* beta  */

/* ---------------------------------------------------------------- */
/* Loop 1: A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]            */
/* ---------------------------------------------------------------- */
    xorq    %rax, %rax              /* i = 0 */
    movq    %rsi, %rbx              /* row ptr = A */
    movq    %rdi, %r15
    subq    $4, %r15                /* n-4 */
.L1_i:
    vbroadcastsd (%rdx,%rax,8), %ymm0   /* u1[i] */
    vbroadcastsd (%r8,%rax,8), %ymm1    /* u2[i] */
    xorq    %r14, %r14                  /* j = 0 */
.L1_j4:
    cmpq    %r15, %r14
    jg      .L1_jt
    vmovupd (%rcx,%r14,8), %ymm2        /* v1[j..j+3] */
    vmovupd (%r9,%r14,8), %ymm3         /* v2[j..j+3] */
    vmulpd  %ymm0, %ymm2, %ymm2         /* u1[i]*v1[j] */
    vmulpd  %ymm1, %ymm3, %ymm3         /* u2[i]*v2[j] */
    vmovupd (%rbx,%r14,8), %ymm4
    vaddpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rbx,%r14,8)
    addq    $4, %r14
    jmp     .L1_j4
.L1_jt:
    cmpq    %rdi, %r14
    jge     .L1_in
    vmovsd  (%rcx,%r14,8), %xmm2
    vmovsd  (%r9,%r14,8), %xmm3
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  (%rbx,%r14,8), %xmm4
    vaddsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rbx,%r14,8)
    incq    %r14
    jmp     .L1_jt
.L1_in:
    leaq    (%rbx,%rdi,8), %rbx
    incq    %rax
    cmpq    %rdi, %rax
    jl      .L1_i

/* row size in bytes, kept in r9 from here on */
    leaq    0(,%rdi,8), %r9

/* ---------------------------------------------------------------- */
/* Loop 2: x[i] += beta * A[j][i] * y[j]   (j outer, blocked by 4)  */
/* ---------------------------------------------------------------- */
    xorq    %rax, %rax              /* j = 0 */
    movq    %rsi, %rbx              /* p0 = A */

.L2_j4:
    leaq    4(%rax), %r14
    cmpq    %rdi, %r14
    jg      .L2_j1
    leaq    (%rbx,%r9), %rdx        /* p1 */
    leaq    (%rdx,%r9), %rcx        /* p2 */
    leaq    (%rcx,%r9), %r8         /* p3 */
    vbroadcastsd (%r12,%rax,8), %ymm0
    vbroadcastsd 8(%r12,%rax,8), %ymm1
    vbroadcastsd 16(%r12,%rax,8), %ymm2
    vbroadcastsd 24(%r12,%rax,8), %ymm3
    xorq    %r14, %r14              /* i = 0 */
    movq    %rdi, %r15
    subq    $4, %r15
.L2b_i4:
    cmpq    %r15, %r14
    jg      .L2b_it
    vmovupd (%r11,%r14,8), %ymm4
    vmovupd (%rbx,%r14,8), %ymm5
    vmulpd  %ymm14, %ymm5, %ymm5
    vmulpd  %ymm0, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd (%rdx,%r14,8), %ymm5
    vmulpd  %ymm14, %ymm5, %ymm5
    vmulpd  %ymm1, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd (%rcx,%r14,8), %ymm5
    vmulpd  %ymm14, %ymm5, %ymm5
    vmulpd  %ymm2, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd (%r8,%r14,8), %ymm5
    vmulpd  %ymm14, %ymm5, %ymm5
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%r14,8)
    addq    $4, %r14
    jmp     .L2b_i4
.L2b_it:
    cmpq    %rdi, %r14
    jge     .L2b_nx
    vmovsd  (%r11,%r14,8), %xmm4
    vmovsd  (%rbx,%r14,8), %xmm5
    vmulsd  %xmm14, %xmm5, %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  (%rdx,%r14,8), %xmm5
    vmulsd  %xmm14, %xmm5, %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  (%rcx,%r14,8), %xmm5
    vmulsd  %xmm14, %xmm5, %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  (%r8,%r14,8), %xmm5
    vmulsd  %xmm14, %xmm5, %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%r14,8)
    incq    %r14
    jmp     .L2b_it
.L2b_nx:
    addq    $4, %rax
    leaq    (%r8,%r9), %rbx         /* p0 += 4 rows */
    jmp     .L2_j4

/* remaining rows (fewer than 4) */
.L2_j1:
    cmpq    %rdi, %rax
    jge     .L2_done
    vbroadcastsd (%r12,%rax,8), %ymm0
    xorq    %r14, %r14
    movq    %rdi, %r15
    subq    $4, %r15
.L2c_i4:
    cmpq    %r15, %r14
    jg      .L2c_it
    vmovupd (%rbx,%r14,8), %ymm5
    vmulpd  %ymm14, %ymm5, %ymm5
    vmulpd  %ymm0, %ymm5, %ymm5
    vmovupd (%r11,%r14,8), %ymm4
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%r14,8)
    addq    $4, %r14
    jmp     .L2c_i4
.L2c_it:
    cmpq    %rdi, %r14
    jge     .L2c_nx
    vmovsd  (%rbx,%r14,8), %xmm5
    vmulsd  %xmm14, %xmm5, %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5
    vmovsd  (%r11,%r14,8), %xmm4
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%r14,8)
    incq    %r14
    jmp     .L2c_it
.L2c_nx:
    addq    %r9, %rbx
    incq    %rax
    jmp     .L2_j1
.L2_done:

/* ---------------------------------------------------------------- */
/* Loop 3: x[i] += z[i]                                             */
/* ---------------------------------------------------------------- */
    xorq    %r14, %r14
    movq    %rdi, %r15
    subq    $4, %r15
.L3_4:
    cmpq    %r15, %r14
    jg      .L3_t
    vmovupd (%r11,%r14,8), %ymm0
    vaddpd  (%r13,%r14,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r14,8)
    addq    $4, %r14
    jmp     .L3_4
.L3_t:
    cmpq    %rdi, %r14
    jge     .L3_done
    vmovsd  (%r11,%r14,8), %xmm0
    vaddsd  (%r13,%r14,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%r14,8)
    incq    %r14
    jmp     .L3_t
.L3_done:

/* ---------------------------------------------------------------- */
/* Loop 4: w[i] += alpha * A[i][j] * x[j]                           */
/* ---------------------------------------------------------------- */
    xorq    %rax, %rax              /* i = 0 */
    movq    %rsi, %rbx              /* row ptr = A */
.L4_i:
    vxorpd  %xmm4, %xmm4, %xmm4     /* acc0 */
    vxorpd  %xmm5, %xmm5, %xmm5     /* acc1 */
    xorq    %r14, %r14              /* j = 0 */
    movq    %rdi, %r15
    subq    $8, %r15
.L4_j8:
    cmpq    %r15, %r14
    jg      .L4_j4
    vmovupd (%rbx,%r14,8), %ymm0
    vmovupd 32(%rbx,%r14,8), %ymm1
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vmulpd  (%r11,%r14,8), %ymm0, %ymm0
    vmulpd  32(%r11,%r14,8), %ymm1, %ymm1
    vaddpd  %ymm0, %ymm4, %ymm4
    vaddpd  %ymm1, %ymm5, %ymm5
    addq    $8, %r14
    jmp     .L4_j8
.L4_j4:
    movq    %rdi, %r15
    subq    $4, %r15
    cmpq    %r15, %r14
    jg      .L4_red
    vmovupd (%rbx,%r14,8), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  (%r11,%r14,8), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    addq    $4, %r14
.L4_red:
    vaddpd  %ymm5, %ymm4, %ymm4
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vaddsd  (%r10,%rax,8), %xmm4, %xmm4   /* + w[i] */
.L4_sc:
    cmpq    %rdi, %r14
    jge     .L4_st
    vmovsd  (%rbx,%r14,8), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmulsd  (%r11,%r14,8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4
    incq    %r14
    jmp     .L4_sc
.L4_st:
    vmovsd  %xmm4, (%r10,%rax,8)
    addq    %r9, %rbx
    incq    %rax
    cmpq    %rdi, %rax
    jl      .L4_i

.Lret:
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
