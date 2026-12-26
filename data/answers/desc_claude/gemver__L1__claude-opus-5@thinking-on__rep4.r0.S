/* gemver: x86-64 / AVX2 implementation
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 * Register assignment of incoming arguments:
 *   rdi = n          xmm0 = alpha     xmm1 = beta      rsi = A
 *   rdx = u1         rcx  = v1        r8   = u2        r9  = v2
 *   8(%rsp) = w     16(%rsp) = x     24(%rsp) = y     32(%rsp) = z
 */

    .text
    .globl  gemver
    .type   gemver, @function
    .p2align 4
gemver:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    /* 48 bytes pushed: return address now at 48(%rsp) */
    movq    56(%rsp), %r12          /* w */
    movq    64(%rsp), %r13          /* x */
    movq    72(%rsp), %r14          /* y */
    movq    80(%rsp), %r15          /* z */

    testq   %rdi, %rdi
    jle     .Ldone

    vmovapd %xmm0, %xmm14           /* alpha */
    vmovapd %xmm1, %xmm15           /* beta  */

    movq    %rdi, %rbx
    andq    $-4, %rbx               /* n4 = n & ~3 */

/* ------------------------------------------------------------------ */
/* Phase 1:  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]                      */
/* ------------------------------------------------------------------ */
    xorq    %rax, %rax              /* i = 0        */
    movq    %rsi, %rbp              /* row ptr = A  */
    .p2align 4
.L1row:
    vbroadcastsd (%rdx,%rax,8), %ymm0       /* u1[i] */
    vbroadcastsd (%r8,%rax,8), %ymm1        /* u2[i] */
    xorq    %r10, %r10
    testq   %rbx, %rbx
    jz      .L1tail
    .p2align 4
.L1vec:
    vmovupd (%rcx,%r10,8), %ymm2            /* v1[j..] */
    vmulpd  %ymm0, %ymm2, %ymm2
    vmovupd (%r9,%r10,8), %ymm3             /* v2[j..] */
    vmulpd  %ymm1, %ymm3, %ymm3
    vmovupd (%rbp,%r10,8), %ymm4            /* A[i][j..] */
    vaddpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rbp,%r10,8)
    addq    $4, %r10
    cmpq    %rbx, %r10
    jb      .L1vec
.L1tail:
    cmpq    %rdi, %r10
    jae     .L1next
    .p2align 4
.L1s:
    vmovsd  (%rcx,%r10,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  (%r9,%r10,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  (%rbp,%r10,8), %xmm4
    vaddsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rbp,%r10,8)
    incq    %r10
    cmpq    %rdi, %r10
    jb      .L1s
.L1next:
    leaq    (%rbp,%rdi,8), %rbp
    incq    %rax
    cmpq    %rdi, %rax
    jb      .L1row

/* ------------------------------------------------------------------ */
/* Phase 2:  x[i] += beta * sum_j A[j][i]*y[j]                         */
/*           done row-wise:  for j: x[:] += (beta*y[j]) * A[j][:]      */
/* ------------------------------------------------------------------ */
    xorq    %rax, %rax              /* j = 0 */
    movq    %rsi, %rbp              /* row ptr = A */
    .p2align 4
.L2row:
    vmulsd  (%r14,%rax,8), %xmm15, %xmm0    /* beta * y[j] */
    vbroadcastsd %xmm0, %ymm0
    xorq    %r10, %r10
    testq   %rbx, %rbx
    jz      .L2tail
    .p2align 4
.L2vec:
    vmovupd (%rbp,%r10,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r13,%r10,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%r10,8)
    addq    $4, %r10
    cmpq    %rbx, %r10
    jb      .L2vec
.L2tail:
    cmpq    %rdi, %r10
    jae     .L2next
    .p2align 4
.L2s:
    vmovsd  (%rbp,%r10,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r13,%r10,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%r10,8)
    incq    %r10
    cmpq    %rdi, %r10
    jb      .L2s
.L2next:
    leaq    (%rbp,%rdi,8), %rbp
    incq    %rax
    cmpq    %rdi, %rax
    jb      .L2row

/* ------------------------------------------------------------------ */
/* Phase 3:  x[i] += z[i]                                              */
/* ------------------------------------------------------------------ */
    xorq    %r10, %r10
    testq   %rbx, %rbx
    jz      .L3tail
    .p2align 4
.L3vec:
    vmovupd (%r13,%r10,8), %ymm0
    vaddpd  (%r15,%r10,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%r10,8)
    addq    $4, %r10
    cmpq    %rbx, %r10
    jb      .L3vec
.L3tail:
    cmpq    %rdi, %r10
    jae     .L4init
    .p2align 4
.L3s:
    vmovsd  (%r13,%r10,8), %xmm0
    vaddsd  (%r15,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%r10,8)
    incq    %r10
    cmpq    %rdi, %r10
    jb      .L3s

/* ------------------------------------------------------------------ */
/* Phase 4:  w[i] += alpha * sum_j A[i][j]*x[j]                        */
/* ------------------------------------------------------------------ */
.L4init:
    movq    %rdi, %r11
    andq    $-16, %r11              /* n16 = n & ~15 */
    xorq    %rax, %rax              /* i = 0 */
    movq    %rsi, %rbp              /* row ptr = A */
    .p2align 4
.L4row:
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7
    xorq    %r10, %r10
    testq   %r11, %r11
    jz      .L4comb
    .p2align 4
.L4v16:
    vmovupd (%rbp,%r10,8), %ymm0
    vmulpd  (%r13,%r10,8), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    vmovupd 32(%rbp,%r10,8), %ymm1
    vmulpd  32(%r13,%r10,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm5, %ymm5
    vmovupd 64(%rbp,%r10,8), %ymm2
    vmulpd  64(%r13,%r10,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm6, %ymm6
    vmovupd 96(%rbp,%r10,8), %ymm3
    vmulpd  96(%r13,%r10,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm7, %ymm7
    addq    $16, %r10
    cmpq    %r11, %r10
    jb      .L4v16
.L4comb:
    vaddpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm7, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4
    cmpq    %rbx, %r10
    jae     .L4red
    .p2align 4
.L4v4:
    vmovupd (%rbp,%r10,8), %ymm0
    vmulpd  (%r13,%r10,8), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    addq    $4, %r10
    cmpq    %rbx, %r10
    jb      .L4v4
.L4red:
    vextractf128 $1, %ymm4, %xmm0
    vaddpd  %xmm0, %xmm4, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    cmpq    %rdi, %r10
    jae     .L4fin
    .p2align 4
.L4s:
    vmovsd  (%rbp,%r10,8), %xmm1
    vmulsd  (%r13,%r10,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r10
    cmpq    %rdi, %r10
    jb      .L4s
.L4fin:
    vmulsd  %xmm14, %xmm0, %xmm0            /* alpha * dot */
    vaddsd  (%r12,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r12,%rax,8)
    leaq    (%rbp,%rdi,8), %rbp
    incq    %rax
    cmpq    %rdi, %rax
    jb      .L4row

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
