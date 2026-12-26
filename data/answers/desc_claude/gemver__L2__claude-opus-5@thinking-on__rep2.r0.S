/* gemver: x86-64 / AVX2, System V ABI
 *
 *  void gemver(long n, double alpha, double beta, double *A,
 *              const double *u1, const double *v1,
 *              const double *u2, const double *v2,
 *              double *w, double *x, const double *y, const double *z)
 *
 *  A = A + u1*v1^T + u2*v2^T
 *  x = x + beta*A^T*y + z
 *  w = w + alpha*A*x
 *
 *  Register map (integer args):
 *    rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
 *    xmm0 = alpha, xmm1 = beta
 *    stack: 16(%rbp)=w, 24(%rbp)=x, 32(%rbp)=y, 40(%rbp)=z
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

    /* keep scalars alpha/beta in high xmm regs (never written as ymm) */
    vmovapd %xmm0, %xmm11           /* alpha */
    vmovapd %xmm1, %xmm12           /* beta  */

    movq    16(%rbp), %r10          /* w */
    movq    24(%rbp), %r11          /* x */
    movq    32(%rbp), %rbx          /* y */
    movq    40(%rbp), %r12          /* z */

    movq    %rdi, %r15
    andq    $-4, %r15               /* n4 = n & ~3 : vector trip count */

/* ---------------------------------------------------------------- */
/* Step 1+2a: for each row i:                                       */
/*    A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]                          */
/*    x[j]    += (beta*y[i]) * A[i][j]                              */
/* ---------------------------------------------------------------- */
    xorl    %r13d, %r13d            /* i = 0 */
    movq    %rsi, %r14              /* row pointer = A */
.L1i:
    cmpq    %rdi, %r13
    jae     .L1done

    vbroadcastsd (%rdx,%r13,8), %ymm3        /* u1[i] */
    vbroadcastsd (%r8,%r13,8), %ymm4         /* u2[i] */
    vmovsd  (%rbx,%r13,8), %xmm5             /* y[i]  */
    vmulsd  %xmm12, %xmm5, %xmm5             /* beta*y[i] */
    vbroadcastsd %xmm5, %ymm5

    xorl    %eax, %eax                       /* j = 0 */
    testq   %r15, %r15
    jz      .L1jt
.L1j:
    vmovupd (%rcx,%rax,8), %ymm6             /* v1[j..j+3] */
    vmulpd  %ymm3, %ymm6, %ymm6              /* u1[i]*v1[j] */
    vmovupd (%r9,%rax,8), %ymm7              /* v2[j..j+3] */
    vmulpd  %ymm4, %ymm7, %ymm7              /* u2[i]*v2[j] */
    vaddpd  %ymm7, %ymm6, %ymm6
    vaddpd  (%r14,%rax,8), %ymm6, %ymm6      /* + A[i][j] */
    vmovupd %ymm6, (%r14,%rax,8)             /* store new A row */
    vmulpd  %ymm5, %ymm6, %ymm6              /* (beta*y[i])*A[i][j] */
    vaddpd  (%r11,%rax,8), %ymm6, %ymm6
    vmovupd %ymm6, (%r11,%rax,8)             /* x[j] += ... */
    addq    $4, %rax
    cmpq    %r15, %rax
    jb      .L1j
.L1jt:
    cmpq    %rdi, %rax
    jae     .L1inext
    vmovsd  (%rcx,%rax,8), %xmm6
    vmulsd  %xmm3, %xmm6, %xmm6
    vmovsd  (%r9,%rax,8), %xmm7
    vmulsd  %xmm4, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vaddsd  (%r14,%rax,8), %xmm6, %xmm6
    vmovsd  %xmm6, (%r14,%rax,8)
    vmulsd  %xmm5, %xmm6, %xmm6
    vaddsd  (%r11,%rax,8), %xmm6, %xmm6
    vmovsd  %xmm6, (%r11,%rax,8)
    incq    %rax
    jmp     .L1jt
.L1inext:
    leaq    (%r14,%rdi,8), %r14     /* row += n */
    incq    %r13
    jmp     .L1i
.L1done:

/* ---------------------------------------------------------------- */
/* Step 2b: x[j] += z[j]                                            */
/* ---------------------------------------------------------------- */
    xorl    %eax, %eax
    testq   %r15, %r15
    jz      .L2t
.L2v:
    vmovupd (%r11,%rax,8), %ymm0
    vaddpd  (%r12,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rax,8)
    addq    $4, %rax
    cmpq    %r15, %rax
    jb      .L2v
.L2t:
    cmpq    %rdi, %rax
    jae     .L3
    vmovsd  (%r11,%rax,8), %xmm0
    vaddsd  (%r12,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rax,8)
    incq    %rax
    jmp     .L2t

/* ---------------------------------------------------------------- */
/* Step 3: w[i] += alpha * sum_j A[i][j]*x[j]                       */
/* ---------------------------------------------------------------- */
.L3:
    movq    %rdi, %rcx
    andq    $-8, %rcx               /* n8 = n & ~7 */
    xorl    %r13d, %r13d
    movq    %rsi, %r14
.L3i:
    cmpq    %rdi, %r13
    jae     .L3done

    vxorpd  %xmm0, %xmm0, %xmm0     /* also zeroes upper ymm0 */
    vxorpd  %xmm1, %xmm1, %xmm1
    xorl    %eax, %eax

    testq   %rcx, %rcx
    jz      .L3j4
.L3j8:
    vmovupd (%r14,%rax,8), %ymm2
    vmulpd  (%r11,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd 32(%r14,%rax,8), %ymm3
    vmulpd  32(%r11,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $8, %rax
    cmpq    %rcx, %rax
    jb      .L3j8
.L3j4:
    vaddpd  %ymm1, %ymm0, %ymm0
    cmpq    %r15, %rax              /* at most one 4-wide block left */
    jae     .L3hsum
    vmovupd (%r14,%rax,8), %ymm2
    vmulpd  (%r11,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %rax
.L3hsum:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
.L3jt:
    cmpq    %rdi, %rax
    jae     .L3store
    vmovsd  (%r14,%rax,8), %xmm2
    vmulsd  (%r11,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %rax
    jmp     .L3jt
.L3store:
    vmulsd  %xmm11, %xmm0, %xmm0    /* * alpha */
    vaddsd  (%r10,%r13,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%r13,8)
    leaq    (%r14,%rdi,8), %r14
    incq    %r13
    jmp     .L3i
.L3done:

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
