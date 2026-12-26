    .text
    .globl  gemver
    .type   gemver, @function

/*
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x,
 *             const double *y, const double *z)
 *
 * System V AMD64 calling convention:
 *   rdi        = n
 *   xmm0       = alpha
 *   xmm1       = beta
 *   rsi        = A
 *   rdx        = u1
 *   rcx        = v1
 *   r8         = u2
 *   r9         = v2
 *   [rbp+16]   = w     (after the prologue below)
 *   [rbp+24]   = x
 *   [rbp+32]   = y
 *   [rbp+40]   = z
 */
gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    24(%rbp), %rbx              /* rbx = x */
    movq    32(%rbp), %r12              /* r12 = y */
    movq    40(%rbp), %r13              /* r13 = z */

    movq    %rdi, %r11
    andq    $-4, %r11                   /* r11 = n & ~3 (vector loop limit) */

    /* ================= Step 1: A = A + u1 v1^T + u2 v2^T ================= */
    xorq    %r14, %r14                  /* i = 0 */
.Ls1_outer:
    cmpq    %rdi, %r14
    jge     .Ls1_done
    movq    %r14, %r15
    imulq   %rdi, %r15
    leaq    (%rsi,%r15,8), %r15         /* r15 = &A[i*n] */

    vbroadcastsd (%rdx,%r14,8), %ymm2   /* ymm2 = u1[i] in all lanes */
    vbroadcastsd (%r8,%r14,8), %ymm3    /* ymm3 = u2[i] in all lanes */

    xorq    %r10, %r10                  /* j = 0 */
.Ls1_vec:
    cmpq    %r11, %r10
    jge     .Ls1_tail
    vmovupd (%r15,%r10,8), %ymm4        /* A[i][j..j+3] */
    vmovupd (%rcx,%r10,8), %ymm5        /* v1[j..j+3] */
    vmulpd  %ymm2, %ymm5, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4
    vmovupd (%r9,%r10,8), %ymm5         /* v2[j..j+3] */
    vmulpd  %ymm3, %ymm5, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4
    vmovupd %ymm4, (%r15,%r10,8)
    addq    $4, %r10
    jmp     .Ls1_vec
.Ls1_tail:
    cmpq    %rdi, %r10
    jge     .Ls1_next
    vmovsd  (%r15,%r10,8), %xmm4
    vmovsd  (%rcx,%r10,8), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm6         /* xmm2 low lane = u1[i] */
    vaddsd  %xmm6, %xmm4, %xmm4
    vmovsd  (%r9,%r10,8), %xmm5
    vmulsd  %xmm3, %xmm5, %xmm6         /* xmm3 low lane = u2[i] */
    vaddsd  %xmm6, %xmm4, %xmm4
    vmovsd  %xmm4, (%r15,%r10,8)
    incq    %r10
    jmp     .Ls1_tail
.Ls1_next:
    incq    %r14
    jmp     .Ls1_outer
.Ls1_done:

    /* ========= Step 2: x = x + beta * A^T y + z ========= */
    /* Accumulate row by row: x[j] += beta*y[i]*A[i][j] for every i,       */
    /* which computes x += beta * A^T y.  z is added afterwards.           */
    xorq    %r14, %r14                  /* i = 0 */
.Ls2_outer:
    cmpq    %rdi, %r14
    jge     .Ls2_z
    movq    %r14, %r15
    imulq   %rdi, %r15
    leaq    (%rsi,%r15,8), %r15         /* r15 = &A[i*n] */

    vmovsd  (%r12,%r14,8), %xmm3        /* y[i] */
    vmulsd  %xmm1, %xmm3, %xmm3         /* beta * y[i] */
    vbroadcastsd %xmm3, %ymm2           /* AVX2 broadcast */

    xorq    %r10, %r10                  /* j = 0 */
.Ls2_vec:
    cmpq    %r11, %r10
    jge     .Ls2_tail
    vmovupd (%rbx,%r10,8), %ymm4        /* x[j..j+3] */
    vmovupd (%r15,%r10,8), %ymm5        /* A[i][j..j+3] */
    vmulpd  %ymm2, %ymm5, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4
    vmovupd %ymm4, (%rbx,%r10,8)
    addq    $4, %r10
    jmp     .Ls2_vec
.Ls2_tail:
    cmpq    %rdi, %r10
    jge     .Ls2_next
    vmovsd  (%rbx,%r10,8), %xmm4
    vmovsd  (%r15,%r10,8), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm6         /* xmm2 low lane = beta*y[i] */
    vaddsd  %xmm6, %xmm4, %xmm4
    vmovsd  %xmm4, (%rbx,%r10,8)
    incq    %r10
    jmp     .Ls2_tail
.Ls2_next:
    incq    %r14
    jmp     .Ls2_outer

.Ls2_z:                                 /* x = x + z */
    xorq    %r10, %r10
.Ls2_zvec:
    cmpq    %r11, %r10
    jge     .Ls2_ztail
    vmovupd (%rbx,%r10,8), %ymm4
    vaddpd  (%r13,%r10,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rbx,%r10,8)
    addq    $4, %r10
    jmp     .Ls2_zvec
.Ls2_ztail:
    cmpq    %rdi, %r10
    jge     .Ls2_done
    vmovsd  (%rbx,%r10,8), %xmm4
    vaddsd  (%r13,%r10,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rbx,%r10,8)
    incq    %r10
    jmp     .Ls2_ztail
.Ls2_done:

    /* ========= Step 3: w = w + alpha * A x ========= */
    movq    16(%rbp), %rax              /* rax = w */
    xorq    %r14, %r14                  /* i = 0 */
.Ls3_outer:
    cmpq    %rdi, %r14
    jge     .Ls3_done
    movq    %r14, %r15
    imulq   %rdi, %r15
    leaq    (%rsi,%r15,8), %r15         /* r15 = &A[i*n] */

    vxorpd  %ymm7, %ymm7, %ymm7         /* dot product accumulator */

    xorq    %r10, %r10                  /* j = 0 */
.Ls3_vec:
    cmpq    %r11, %r10
    jge     .Ls3_hsum
    vmovupd (%r15,%r10,8), %ymm5        /* A[i][j..j+3] */
    vmulpd  (%rbx,%r10,8), %ymm5, %ymm6 /* * x[j..j+3] */
    vaddpd  %ymm6, %ymm7, %ymm7
    addq    $4, %r10
    jmp     .Ls3_vec
.Ls3_hsum:                              /* horizontal sum of ymm7 */
    vextractf128 $1, %ymm7, %xmm8
    vaddpd  %xmm8, %xmm7, %xmm7
    vpermilpd $1, %xmm7, %xmm8
    vaddpd  %xmm8, %xmm7, %xmm7         /* low lane = vector partial sum */
.Ls3_tail:
    cmpq    %rdi, %r10
    jge     .Ls3_scale
    vmovsd  (%r15,%r10,8), %xmm5
    vmulsd  (%rbx,%r10,8), %xmm5, %xmm6
    vaddsd  %xmm6, %xmm7, %xmm7
    incq    %r10
    jmp     .Ls3_tail
.Ls3_scale:
    vmulsd  %xmm0, %xmm7, %xmm7         /* alpha * dot */
    vmovsd  (%rax,%r14,8), %xmm4
    vaddsd  %xmm4, %xmm7, %xmm7
    vmovsd  %xmm7, (%rax,%r14,8)        /* w[i] += alpha * dot */
    incq    %r14
    jmp     .Ls3_outer
.Ls3_done:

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
