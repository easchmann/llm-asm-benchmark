/* gemver: x86-64 SysV, AT&T syntax, AVX/AVX2 (no FMA, no AVX-512)
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 *   A  = A + u1*v1^T + u2*v2^T
 *   x  = x + beta * A^T * y + z
 *   w  = w + alpha * A * x
 *
 * Argument registers:
 *   rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A,
 *   rdx = u1, rcx = v1, r8 = u2, r9 = v2,
 *   stack: w, x, y, z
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
    /* return address is at 48(%rsp) after 6 pushes */
    movq    56(%rsp), %r12          /* w */
    movq    64(%rsp), %r13          /* x */
    movq    72(%rsp), %r14          /* y */
    movq    80(%rsp), %r15          /* z */

    vmovapd %xmm0, %xmm14           /* alpha */
    vmovapd %xmm1, %xmm15           /* beta  */

    testq   %rdi, %rdi
    jle     .Lend

    movq    %rdi, %r10
    shlq    $3, %r10                /* r10 = n*8 (row stride in bytes) */
    movq    %rdi, %r11
    andq    $-4, %r11               /* r11 = n & ~3 (vector/unroll limit) */

/* ------------------------------------------------------------------ */
/* Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]                      */
/* ------------------------------------------------------------------ */
    movq    %rsi, %rbx              /* row pointer = A */
    xorq    %rax, %rax              /* i = 0 */
.L1i:
    vbroadcastsd (%rdx,%rax,8), %ymm2       /* u1[i] */
    vbroadcastsd (%r8,%rax,8), %ymm3        /* u2[i] */
    xorq    %rbp, %rbp                      /* j = 0 */
    testq   %r11, %r11
    jz      .L1tail
.L1j:
    vmovupd (%rcx,%rbp,8), %ymm4            /* v1[j..j+3] */
    vmovupd (%r9,%rbp,8), %ymm5             /* v2[j..j+3] */
    vmulpd  %ymm2, %ymm4, %ymm4
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vaddpd  (%rbx,%rbp,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rbx,%rbp,8)
    addq    $4, %rbp
    cmpq    %r11, %rbp
    jb      .L1j
.L1tail:
    cmpq    %rdi, %rbp
    jae     .L1next
.L1t:
    vmovsd  (%rcx,%rbp,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vmovsd  (%r9,%rbp,8), %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vaddsd  (%rbx,%rbp,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rbx,%rbp,8)
    incq    %rbp
    cmpq    %rdi, %rbp
    jb      .L1t
.L1next:
    addq    %r10, %rbx
    incq    %rax
    cmpq    %rdi, %rax
    jb      .L1i

/* ------------------------------------------------------------------ */
/* Phase 2a: x[i] += z[i]                                             */
/* ------------------------------------------------------------------ */
    xorq    %rbp, %rbp
    testq   %r11, %r11
    jz      .L2atail
.L2a:
    vmovupd (%r13,%rbp,8), %ymm4
    vaddpd  (%r15,%rbp,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rbp,8)
    addq    $4, %rbp
    cmpq    %r11, %rbp
    jb      .L2a
.L2atail:
    cmpq    %rdi, %rbp
    jae     .L2b
.L2at:
    vmovsd  (%r13,%rbp,8), %xmm4
    vaddsd  (%r15,%rbp,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%rbp,8)
    incq    %rbp
    cmpq    %rdi, %rbp
    jb      .L2at

/* ------------------------------------------------------------------ */
/* Phase 2b: x[:] += (beta*y[j]) * A[j][:]   for every row j          */
/*   (row-wise accumulation == x += beta * A^T * y)                   */
/* ------------------------------------------------------------------ */
.L2b:
    movq    %rsi, %rbx              /* row base of block */
    movq    %r10, %r9
    shlq    $2, %r9                 /* r9 = 4 * row stride */
    xorq    %rax, %rax              /* j = 0 */
    testq   %r11, %r11
    jz      .L2b_rem

.L2b_row4:
    leaq    (%rbx,%r10,1), %rdx     /* row j+1 */
    leaq    (%rbx,%r10,2), %rcx     /* row j+2 */
    leaq    (%rcx,%r10,1), %r8      /* row j+3 */

    vmovsd  (%r14,%rax,8), %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2
    vmovsd  8(%r14,%rax,8), %xmm3
    vmulsd  %xmm15, %xmm3, %xmm3
    vbroadcastsd %xmm3, %ymm3
    vmovsd  16(%r14,%rax,8), %xmm5
    vmulsd  %xmm15, %xmm5, %xmm5
    vbroadcastsd %xmm5, %ymm5
    vmovsd  24(%r14,%rax,8), %xmm6
    vmulsd  %xmm15, %xmm6, %xmm6
    vbroadcastsd %xmm6, %ymm6

    xorq    %rbp, %rbp
.L2b_col:
    vmovupd (%r13,%rbp,8), %ymm4
    vmovupd (%rbx,%rbp,8), %ymm7
    vmulpd  %ymm2, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm4, %ymm4
    vmovupd (%rdx,%rbp,8), %ymm7
    vmulpd  %ymm3, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm4, %ymm4
    vmovupd (%rcx,%rbp,8), %ymm7
    vmulpd  %ymm5, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm4, %ymm4
    vmovupd (%r8,%rbp,8), %ymm7
    vmulpd  %ymm6, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rbp,8)
    addq    $4, %rbp
    cmpq    %r11, %rbp
    jb      .L2b_col

    cmpq    %rdi, %rbp
    jae     .L2b_row4_next
.L2b_ct:
    vmovsd  (%r13,%rbp,8), %xmm4
    vmovsd  (%rbx,%rbp,8), %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm4, %xmm4
    vmovsd  (%rdx,%rbp,8), %xmm7
    vmulsd  %xmm3, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm4, %xmm4
    vmovsd  (%rcx,%rbp,8), %xmm7
    vmulsd  %xmm5, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm4, %xmm4
    vmovsd  (%r8,%rbp,8), %xmm7
    vmulsd  %xmm6, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%rbp,8)
    incq    %rbp
    cmpq    %rdi, %rbp
    jb      .L2b_ct
.L2b_row4_next:
    addq    %r9, %rbx
    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .L2b_row4

.L2b_rem:
    cmpq    %rdi, %rax
    jae     .L3
.L2b_row1:
    vmovsd  (%r14,%rax,8), %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2
    xorq    %rbp, %rbp
    testq   %r11, %r11
    jz      .L2b_r1_tail
.L2b_r1_col:
    vmovupd (%rbx,%rbp,8), %ymm7
    vmulpd  %ymm2, %ymm7, %ymm7
    vaddpd  (%r13,%rbp,8), %ymm7, %ymm7
    vmovupd %ymm7, (%r13,%rbp,8)
    addq    $4, %rbp
    cmpq    %r11, %rbp
    jb      .L2b_r1_col
.L2b_r1_tail:
    cmpq    %rdi, %rbp
    jae     .L2b_row1_next
.L2b_r1_t:
    vmovsd  (%rbx,%rbp,8), %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vaddsd  (%r13,%rbp,8), %xmm7, %xmm7
    vmovsd  %xmm7, (%r13,%rbp,8)
    incq    %rbp
    cmpq    %rdi, %rbp
    jb      .L2b_r1_t
.L2b_row1_next:
    addq    %r10, %rbx
    incq    %rax
    cmpq    %rdi, %rax
    jb      .L2b_row1

/* ------------------------------------------------------------------ */
/* Phase 3: w[i] += alpha * (A[i][:] . x[:])                          */
/* ------------------------------------------------------------------ */
.L3:
    movq    %rsi, %rbx
    movq    %r10, %r9
    shlq    $2, %r9
    xorq    %rax, %rax
    testq   %r11, %r11
    jz      .L3_rem

.L3_row4:
    leaq    (%rbx,%r10,1), %rdx
    leaq    (%rbx,%r10,2), %rcx
    leaq    (%rcx,%r10,1), %r8

    vxorpd  %xmm8, %xmm8, %xmm8
    vxorpd  %xmm9, %xmm9, %xmm9
    vxorpd  %xmm10, %xmm10, %xmm10
    vxorpd  %xmm11, %xmm11, %xmm11

    xorq    %rbp, %rbp
.L3_col:
    vmovupd (%r13,%rbp,8), %ymm4            /* x[j..j+3] */
    vmovupd (%rbx,%rbp,8), %ymm7
    vmulpd  %ymm4, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm8, %ymm8
    vmovupd (%rdx,%rbp,8), %ymm7
    vmulpd  %ymm4, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm9, %ymm9
    vmovupd (%rcx,%rbp,8), %ymm7
    vmulpd  %ymm4, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm10, %ymm10
    vmovupd (%r8,%rbp,8), %ymm7
    vmulpd  %ymm4, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm11, %ymm11
    addq    $4, %rbp
    cmpq    %r11, %rbp
    jb      .L3_col

    /* horizontal reductions */
    vextractf128 $1, %ymm8, %xmm4
    vaddpd  %xmm4, %xmm8, %xmm8
    vunpckhpd %xmm8, %xmm8, %xmm4
    vaddsd  %xmm4, %xmm8, %xmm8

    vextractf128 $1, %ymm9, %xmm4
    vaddpd  %xmm4, %xmm9, %xmm9
    vunpckhpd %xmm9, %xmm9, %xmm4
    vaddsd  %xmm4, %xmm9, %xmm9

    vextractf128 $1, %ymm10, %xmm4
    vaddpd  %xmm4, %xmm10, %xmm10
    vunpckhpd %xmm10, %xmm10, %xmm4
    vaddsd  %xmm4, %xmm10, %xmm10

    vextractf128 $1, %ymm11, %xmm4
    vaddpd  %xmm4, %xmm11, %xmm11
    vunpckhpd %xmm11, %xmm11, %xmm4
    vaddsd  %xmm4, %xmm11, %xmm11

    cmpq    %rdi, %rbp
    jae     .L3_store4
.L3_ct:
    vmovsd  (%r13,%rbp,8), %xmm4
    vmovsd  (%rbx,%rbp,8), %xmm7
    vmulsd  %xmm4, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm8, %xmm8
    vmovsd  (%rdx,%rbp,8), %xmm7
    vmulsd  %xmm4, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm9, %xmm9
    vmovsd  (%rcx,%rbp,8), %xmm7
    vmulsd  %xmm4, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm10, %xmm10
    vmovsd  (%r8,%rbp,8), %xmm7
    vmulsd  %xmm4, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm11, %xmm11
    incq    %rbp
    cmpq    %rdi, %rbp
    jb      .L3_ct
.L3_store4:
    vmulsd  %xmm14, %xmm8, %xmm8
    vaddsd  (%r12,%rax,8), %xmm8, %xmm8
    vmovsd  %xmm8, (%r12,%rax,8)
    vmulsd  %xmm14, %xmm9, %xmm9
    vaddsd  8(%r12,%rax,8), %xmm9, %xmm9
    vmovsd  %xmm9, 8(%r12,%rax,8)
    vmulsd  %xmm14, %xmm10, %xmm10
    vaddsd  16(%r12,%rax,8), %xmm10, %xmm10
    vmovsd  %xmm10, 16(%r12,%rax,8)
    vmulsd  %xmm14, %xmm11, %xmm11
    vaddsd  24(%r12,%rax,8), %xmm11, %xmm11
    vmovsd  %xmm11, 24(%r12,%rax,8)

    addq    %r9, %rbx
    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .L3_row4

.L3_rem:
    cmpq    %rdi, %rax
    jae     .Lend
.L3_row1:
    vxorpd  %xmm8, %xmm8, %xmm8
    xorq    %rbp, %rbp
    testq   %r11, %r11
    jz      .L3_r1_tail
.L3_r1_col:
    vmovupd (%rbx,%rbp,8), %ymm7
    vmulpd  (%r13,%rbp,8), %ymm7, %ymm7
    vaddpd  %ymm7, %ymm8, %ymm8
    addq    $4, %rbp
    cmpq    %r11, %rbp
    jb      .L3_r1_col

    vextractf128 $1, %ymm8, %xmm4
    vaddpd  %xmm4, %xmm8, %xmm8
    vunpckhpd %xmm8, %xmm8, %xmm4
    vaddsd  %xmm4, %xmm8, %xmm8
.L3_r1_tail:
    cmpq    %rdi, %rbp
    jae     .L3_r1_store
.L3_r1_t:
    vmovsd  (%rbx,%rbp,8), %xmm7
    vmulsd  (%r13,%rbp,8), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm8, %xmm8
    incq    %rbp
    cmpq    %rdi, %rbp
    jb      .L3_r1_t
.L3_r1_store:
    vmulsd  %xmm14, %xmm8, %xmm8
    vaddsd  (%r12,%rax,8), %xmm8, %xmm8
    vmovsd  %xmm8, (%r12,%rax,8)
    addq    %r10, %rbx
    incq    %rax
    cmpq    %rdi, %rax
    jb      .L3_row1

.Lend:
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
