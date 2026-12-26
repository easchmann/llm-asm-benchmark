/* gemver: x86-64 AT&T syntax, AVX/AVX2 (no FMA, no AVX-512)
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
 *   stack: w, x, y, z
 *
 * Steps:
 *   1) A  = A + u1*v1^T + u2*v2^T        (row-wise, 4-wide)
 *   2) x  = x + beta*A^T*y + z           (row-wise axpy into x, then += z)
 *   3) w  = w + alpha*A*x                (row dot products, 8-wide)
 */

    .text
    .globl  gemver
    .type   gemver, @function
gemver:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* stack args: ret addr at 48(%rsp) */
    movq    56(%rsp), %r12          /* w */
    movq    64(%rsp), %r13          /* x */
    movq    72(%rsp), %r14          /* y */
    movq    80(%rsp), %r15          /* z */

    movq    %rdi, %r10              /* n */
    testq   %r10, %r10
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm14      /* alpha broadcast */
    vmovapd %xmm1, %xmm15           /* beta (scalar) */

    movq    %r10, %rdi
    andq    $-4, %rdi               /* n4 = n & ~3 */

/* ------------------------------------------------------------------ */
/* Step 1: A += u1*v1^T + u2*v2^T                                      */
/* ------------------------------------------------------------------ */
    xorq    %rbx, %rbx              /* i = 0 */
    movq    %rsi, %r11              /* row pointer = A */
    .p2align 4
.L1i:
    vbroadcastsd (%rdx,%rbx,8), %ymm0   /* u1[i] */
    vbroadcastsd (%r8,%rbx,8), %ymm1    /* u2[i] */
    xorq    %rax, %rax
    testq   %rdi, %rdi
    je      .L1tail
    .p2align 4
.L1j:
    vmovupd (%rcx,%rax,8), %ymm2        /* v1[j..] */
    vmovupd (%r9,%rax,8), %ymm3         /* v2[j..] */
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vmovupd (%r11,%rax,8), %ymm4
    vaddpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax,8)
    addq    $4, %rax
    cmpq    %rdi, %rax
    jb      .L1j
.L1tail:
    cmpq    %r10, %rax
    jae     .L1next
    .p2align 4
.L1jt:
    vmovsd  (%rcx,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  (%r9,%rax,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  (%r11,%rax,8), %xmm4
    vaddsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rax,8)
    incq    %rax
    cmpq    %r10, %rax
    jb      .L1jt
.L1next:
    leaq    (%r11,%r10,8), %r11
    incq    %rbx
    cmpq    %r10, %rbx
    jb      .L1i

/* ------------------------------------------------------------------ */
/* Step 2: x += beta * A^T * y ; then x += z                           */
/* ------------------------------------------------------------------ */
    xorq    %rbx, %rbx              /* i = 0 */
    movq    %rsi, %r11              /* row pointer = A */
    .p2align 4
.L2i:
    vmovsd  (%r14,%rbx,8), %xmm2    /* y[i] */
    vmulsd  %xmm15, %xmm2, %xmm2    /* beta*y[i] */
    vbroadcastsd %xmm2, %ymm0
    xorq    %rax, %rax
    testq   %rdi, %rdi
    je      .L2tail
    .p2align 4
.L2j:
    vmovupd (%r11,%rax,8), %ymm4
    vmulpd  %ymm0, %ymm4, %ymm4
    vmovupd (%r13,%rax,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r13,%rax,8)
    addq    $4, %rax
    cmpq    %rdi, %rax
    jb      .L2j
.L2tail:
    cmpq    %r10, %rax
    jae     .L2next
    .p2align 4
.L2jt:
    vmovsd  (%r11,%rax,8), %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    vmovsd  (%r13,%rax,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r13,%rax,8)
    incq    %rax
    cmpq    %r10, %rax
    jb      .L2jt
.L2next:
    leaq    (%r11,%r10,8), %r11
    incq    %rbx
    cmpq    %r10, %rbx
    jb      .L2i

    /* x += z */
    xorq    %rax, %rax
    testq   %rdi, %rdi
    je      .L2ztail
    .p2align 4
.L2z:
    vmovupd (%r13,%rax,8), %ymm0
    vmovupd (%r15,%rax,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    cmpq    %rdi, %rax
    jb      .L2z
.L2ztail:
    cmpq    %r10, %rax
    jae     .L3
    .p2align 4
.L2zt:
    vmovsd  (%r13,%rax,8), %xmm0
    vmovsd  (%r15,%rax,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rax,8)
    incq    %rax
    cmpq    %r10, %rax
    jb      .L2zt

/* ------------------------------------------------------------------ */
/* Step 3: w += alpha * A * x                                          */
/* ------------------------------------------------------------------ */
.L3:
    movq    %r10, %rbp
    andq    $-8, %rbp               /* n8 = n & ~7 */
    xorq    %rbx, %rbx              /* i = 0 */
    movq    %rsi, %r11              /* row pointer = A */
    .p2align 4
.L3i:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    xorq    %rax, %rax
    testq   %rbp, %rbp
    je      .L3j4chk
    .p2align 4
.L3j8:
    vmovupd (%r11,%rax,8), %ymm2
    vmovupd 32(%r11,%rax,8), %ymm3
    vmulpd  (%r13,%rax,8), %ymm2, %ymm2
    vmulpd  32(%r13,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $8, %rax
    cmpq    %rbp, %rax
    jb      .L3j8
.L3j4chk:
    cmpq    %rdi, %rax              /* at most one 4-wide block left */
    jae     .L3hsum
    vmovupd (%r11,%rax,8), %ymm2
    vmulpd  (%r13,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %rax
.L3hsum:
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    cmpq    %r10, %rax
    jae     .L3store
    .p2align 4
.L3jt:
    vmovsd  (%r11,%rax,8), %xmm2
    vmulsd  (%r13,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %rax
    cmpq    %r10, %rax
    jb      .L3jt
.L3store:
    vmulsd  %xmm14, %xmm0, %xmm0    /* alpha * dot */
    vmovsd  (%r12,%rbx,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r12,%rbx,8)
    leaq    (%r11,%r10,8), %r11
    incq    %rbx
    cmpq    %r10, %rbx
    jb      .L3i

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
