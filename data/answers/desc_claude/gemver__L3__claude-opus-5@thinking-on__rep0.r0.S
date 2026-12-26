/* gemver: x86-64 AT&T syntax, System V ABI, AVX/AVX2 (no FMA, no AVX-512)
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 *   A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
 *   x[i]    += beta * sum_j A[j][i]*y[j]
 *   x[i]    += z[i]
 *   w[i]    += alpha * sum_j A[i][j]*x[j]
 *
 * Register usage after prologue:
 *   rdi = n          rsi = A (base)   rdx = u1   rcx = v1
 *   r8  = u2         r9  = v2         r10 = w    r11 = x
 *   rbx = y          rbp = z          r12 = row index
 *   r13 = row ptr    r14 = row stride in bytes   r15 = column index
 *   xmm0 = alpha     xmm1 = beta
 *   (%rsp) = n & ~7  ,  8(%rsp) = n & ~3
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

    movq    56(%rsp), %r10          /* w */
    movq    64(%rsp), %r11          /* x */
    movq    72(%rsp), %rbx          /* y */
    movq    80(%rsp), %rbp          /* z */

    testq   %rdi, %rdi
    jle     .Lret_nostack

    subq    $32, %rsp

    movq    %rdi, %rax
    andq    $-8, %rax
    movq    %rax, (%rsp)            /* n8 = n & ~7 */
    movq    %rdi, %rax
    andq    $-4, %rax
    movq    %rax, 8(%rsp)           /* n4 = n & ~3 */

    movq    %rdi, %r14
    shlq    $3, %r14                /* row stride in bytes */

/* ------------------------------------------------------------------ */
/* Pass 1: update A row by row and accumulate x += (beta*y[i])*A[i][:] */
/* ------------------------------------------------------------------ */
    xorq    %r12, %r12
    movq    %rsi, %r13
.Lp1_row:
    vbroadcastsd (%rdx,%r12,8), %ymm2       /* u1[i] */
    vbroadcastsd (%r8,%r12,8), %ymm3        /* u2[i] */
    vmovsd  (%rbx,%r12,8), %xmm4            /* y[i]  */
    vmulsd  %xmm1, %xmm4, %xmm4             /* beta*y[i] */
    vbroadcastsd %xmm4, %ymm4

    xorq    %r15, %r15
    movq    (%rsp), %rax                    /* n8 */
    testq   %rax, %rax
    jz      .Lp1_tail4

    .p2align 4
.Lp1_j8:
    vmovupd (%r13,%r15,8), %ymm5
    vmovupd 32(%r13,%r15,8), %ymm6
    vmulpd  (%rcx,%r15,8), %ymm2, %ymm7
    vmulpd  32(%rcx,%r15,8), %ymm2, %ymm8
    vaddpd  %ymm7, %ymm5, %ymm5
    vaddpd  %ymm8, %ymm6, %ymm6
    vmulpd  (%r9,%r15,8), %ymm3, %ymm7
    vmulpd  32(%r9,%r15,8), %ymm3, %ymm8
    vaddpd  %ymm7, %ymm5, %ymm5
    vaddpd  %ymm8, %ymm6, %ymm6
    vmovupd %ymm5, (%r13,%r15,8)
    vmovupd %ymm6, 32(%r13,%r15,8)
    vmulpd  %ymm4, %ymm5, %ymm5
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  (%r11,%r15,8), %ymm5, %ymm5
    vaddpd  32(%r11,%r15,8), %ymm6, %ymm6
    vmovupd %ymm5, (%r11,%r15,8)
    vmovupd %ymm6, 32(%r11,%r15,8)
    addq    $8, %r15
    cmpq    %rax, %r15
    jb      .Lp1_j8

.Lp1_tail4:
    movq    8(%rsp), %rax                   /* n4 */
    cmpq    %rax, %r15
    jae     .Lp1_tail1
    vmovupd (%r13,%r15,8), %ymm5
    vmulpd  (%rcx,%r15,8), %ymm2, %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5
    vmulpd  (%r9,%r15,8), %ymm3, %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5
    vmovupd %ymm5, (%r13,%r15,8)
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  (%r11,%r15,8), %ymm5, %ymm5
    vmovupd %ymm5, (%r11,%r15,8)
    addq    $4, %r15

.Lp1_tail1:
    cmpq    %rdi, %r15
    jae     .Lp1_next
.Lp1_j1:
    vmovsd  (%r13,%r15,8), %xmm5
    vmulsd  (%rcx,%r15,8), %xmm2, %xmm7
    vaddsd  %xmm7, %xmm5, %xmm5
    vmulsd  (%r9,%r15,8), %xmm3, %xmm7
    vaddsd  %xmm7, %xmm5, %xmm5
    vmovsd  %xmm5, (%r13,%r15,8)
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  (%r11,%r15,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%r11,%r15,8)
    addq    $1, %r15
    cmpq    %rdi, %r15
    jb      .Lp1_j1

.Lp1_next:
    addq    %r14, %r13
    addq    $1, %r12
    cmpq    %rdi, %r12
    jb      .Lp1_row

/* ------------------------------------------------------------------ */
/* Pass 2: x += z                                                      */
/* ------------------------------------------------------------------ */
    xorq    %r15, %r15
    movq    (%rsp), %rax
    testq   %rax, %rax
    jz      .Lp2_tail4
    .p2align 4
.Lp2_j8:
    vmovupd (%r11,%r15,8), %ymm5
    vmovupd 32(%r11,%r15,8), %ymm6
    vaddpd  (%rbp,%r15,8), %ymm5, %ymm5
    vaddpd  32(%rbp,%r15,8), %ymm6, %ymm6
    vmovupd %ymm5, (%r11,%r15,8)
    vmovupd %ymm6, 32(%r11,%r15,8)
    addq    $8, %r15
    cmpq    %rax, %r15
    jb      .Lp2_j8

.Lp2_tail4:
    movq    8(%rsp), %rax
    cmpq    %rax, %r15
    jae     .Lp2_tail1
    vmovupd (%r11,%r15,8), %ymm5
    vaddpd  (%rbp,%r15,8), %ymm5, %ymm5
    vmovupd %ymm5, (%r11,%r15,8)
    addq    $4, %r15

.Lp2_tail1:
    cmpq    %rdi, %r15
    jae     .Lp3_init
.Lp2_j1:
    vmovsd  (%r11,%r15,8), %xmm5
    vaddsd  (%rbp,%r15,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%r11,%r15,8)
    addq    $1, %r15
    cmpq    %rdi, %r15
    jb      .Lp2_j1

/* ------------------------------------------------------------------ */
/* Pass 3: w[i] += alpha * dot(A[i][:], x[:])                          */
/* ------------------------------------------------------------------ */
.Lp3_init:
    xorq    %r12, %r12
    movq    %rsi, %r13
.Lp3_row:
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    xorq    %r15, %r15
    movq    (%rsp), %rax
    testq   %rax, %rax
    jz      .Lp3_tail4

    .p2align 4
.Lp3_j8:
    vmovupd (%r13,%r15,8), %ymm7
    vmovupd 32(%r13,%r15,8), %ymm8
    vmulpd  (%r11,%r15,8), %ymm7, %ymm7
    vmulpd  32(%r11,%r15,8), %ymm8, %ymm8
    vaddpd  %ymm7, %ymm5, %ymm5
    vaddpd  %ymm8, %ymm6, %ymm6
    addq    $8, %r15
    cmpq    %rax, %r15
    jb      .Lp3_j8

.Lp3_tail4:
    vaddpd  %ymm6, %ymm5, %ymm5
    movq    8(%rsp), %rax
    cmpq    %rax, %r15
    jae     .Lp3_reduce
    vmovupd (%r13,%r15,8), %ymm7
    vmulpd  (%r11,%r15,8), %ymm7, %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5
    addq    $4, %r15

.Lp3_reduce:
    vextractf128 $1, %ymm5, %xmm6
    vaddpd  %xmm6, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5

    cmpq    %rdi, %r15
    jae     .Lp3_fin
.Lp3_j1:
    vmovsd  (%r13,%r15,8), %xmm7
    vmulsd  (%r11,%r15,8), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm5, %xmm5
    addq    $1, %r15
    cmpq    %rdi, %r15
    jb      .Lp3_j1

.Lp3_fin:
    vmulsd  %xmm0, %xmm5, %xmm5
    vaddsd  (%r10,%r12,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%r10,%r12,8)
    addq    %r14, %r13
    addq    $1, %r12
    cmpq    %rdi, %r12
    jb      .Lp3_row

    addq    $32, %rsp
.Lret_nostack:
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
