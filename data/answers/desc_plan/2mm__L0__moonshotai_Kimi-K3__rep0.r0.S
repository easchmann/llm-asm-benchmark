/* mm2.S — x86-64 Linux, System V AMD64 calling convention
 *
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 *   Phase 1: tmp[i][j] = sum_k (alpha * A[i][k]) * B[k][j]
 *   Phase 2: D[i][j]   = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
 *
 * Argument locations:
 *   rdi=ni  rsi=nj  rdx=nk  rcx=nl  r8=tmp  r9=A
 *   xmm0=alpha  xmm1=beta
 *   B = 16(%rbp), C = 24(%rbp), D = 32(%rbp)  (after frame setup)
 *
 * Register allocation:
 *   r12=ni  r13=nj  r14=nk  r15=nl  r8=tmp base
 *   rbx = nj4 (phase 1) / nl4 (phase 2) = inner length rounded down to *4
 *   rax = i, rcx = k, rdx = j
 *   Phase 1: r9=A base, r10=B base, rdi=A row, rsi=tmp row, r11=B row
 *            ymm15 = alpha x4, ymm7 = zero vector, ymm3/4/5 = temps
 *   Phase 2: r9=C base, r10=D base, rsi=tmp row, rdi=D row, r11=C row
 *            ymm14 = beta x4, ymm3/4/5 = temps
 */
    .text
    .globl  mm2
    .type   mm2, @function
mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12                  /* r12 = ni */
    movq    %rsi, %r13                  /* r13 = nj */
    movq    %rdx, %r14                  /* r14 = nk */
    movq    %rcx, %r15                  /* r15 = nl */
    movq    16(%rbp), %r10              /* r10 = B  */

    /* ------------------------- Phase 1 ------------------------- */
    vbroadcastsd %xmm0, %ymm15          /* alpha in all 4 lanes */
    vxorpd  %ymm7, %ymm7, %ymm7         /* zero vector */
    movq    %r13, %rbx
    andq    $-4, %rbx                   /* rbx = nj & -4 */
    xorl    %eax, %eax                  /* i = 0 */
    movq    %r9, %rdi                   /* rdi = &A[i][0]   */
    movq    %r8, %rsi                   /* rsi = &tmp[i][0] */
    jmp     .Lp1_i_test

.Lp1_i_loop:
    /* (a) zero tmp row i: tmp[i][0..nj-1] = 0.0 */
    xorl    %edx, %edx                  /* j = 0 */
    jmp     .Lp1_zero_test
.Lp1_zero_loop:
    vmovupd %ymm7, (%rsi,%rdx,8)
    addq    $4, %rdx
.Lp1_zero_test:
    cmpq    %rbx, %rdx
    jb      .Lp1_zero_loop
    testq   $2, %r13                    /* 2 leftover doubles? */
    jz      .Lp1_zero_no2
    vmovupd %xmm7, (%rsi,%rbx,8)        /* elements nj4, nj4+1 */
.Lp1_zero_no2:
    testq   $1, %r13                    /* 1 leftover double? */
    jz      .Lp1_zero_no1
    vmovsd  %xmm7, -8(%rsi,%r13,8)      /* element nj-1 */
.Lp1_zero_no1:

    /* (b) for k in 0..nk-1: tmp[i][:] += (alpha*A[i][k]) * B[k][:] */
    xorl    %ecx, %ecx                  /* k = 0 */
    movq    %r10, %r11                  /* r11 = &B[k][0] */
    jmp     .Lp1_k_test
.Lp1_k_loop:
    vmovsd  (%rdi,%rcx,8), %xmm3        /* A[i][k] */
    vmulsd  %xmm0, %xmm3, %xmm3         /* s = alpha * A[i][k] */
    vbroadcastsd %xmm3, %ymm3           /* s in all lanes, s also in xmm3 low */
    xorl    %edx, %edx                  /* j = 0 */
    jmp     .Lp1_j_test
.Lp1_j_loop:
    vmovupd (%r11,%rdx,8), %ymm4        /* B[k][j..j+3]      */
    vmulpd  %ymm3, %ymm4, %ymm4         /* s * B             */
    vmovupd (%rsi,%rdx,8), %ymm5        /* tmp[i][j..j+3]    */
    vaddpd  %ymm4, %ymm5, %ymm5         /* tmp + s*B         */
    vmovupd %ymm5, (%rsi,%rdx,8)
    addq    $4, %rdx
.Lp1_j_test:
    cmpq    %rbx, %rdx
    jb      .Lp1_j_loop
    testq   $2, %r13
    jz      .Lp1_k_no2
    vmovupd (%r11,%rbx,8), %xmm4        /* 128-bit step at j = nj4 */
    vmulpd  %xmm3, %xmm4, %xmm4
    vmovupd (%rsi,%rbx,8), %xmm5
    vaddpd  %xmm4, %xmm5, %xmm5
    vmovupd %xmm5, (%rsi,%rbx,8)
.Lp1_k_no2:
    testq   $1, %r13
    jz      .Lp1_k_no1
    vmovsd  -8(%r11,%r13,8), %xmm4      /* scalar step at j = nj-1 */
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  -8(%rsi,%r13,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, -8(%rsi,%r13,8)
.Lp1_k_no1:
    incq    %rcx
    leaq    (%r11,%r13,8), %r11         /* B row += nj */
.Lp1_k_test:
    cmpq    %r14, %rcx
    jb      .Lp1_k_loop

    incq    %rax
    leaq    (%rdi,%r14,8), %rdi         /* A row   += nk */
    leaq    (%rsi,%r13,8), %rsi         /* tmp row += nj */
.Lp1_i_test:
    cmpq    %r12, %rax
    jb      .Lp1_i_loop

    /* ------------------------- Phase 2 ------------------------- */
    movq    24(%rbp), %r9               /* r9  = C */
    movq    32(%rbp), %r10              /* r10 = D */
    movq    %r15, %rbx
    andq    $-4, %rbx                   /* rbx = nl & -4 */
    vbroadcastsd %xmm1, %ymm14          /* beta in all 4 lanes */
    xorl    %eax, %eax                  /* i = 0 */
    movq    %r8, %rsi                   /* rsi = &tmp[i][0] */
    movq    %r10, %rdi                  /* rdi = &D[i][0]   */
    jmp     .Lp2_i_test

.Lp2_i_loop:
    /* (a) D[i][:] *= beta */
    xorl    %edx, %edx                  /* j = 0 */
    jmp     .Lp2_scale_test
.Lp2_scale_loop:
    vmovupd (%rdi,%rdx,8), %ymm4
    vmulpd  %ymm14, %ymm4, %ymm4
    vmovupd %ymm4, (%rdi,%rdx,8)
    addq    $4, %rdx
.Lp2_scale_test:
    cmpq    %rbx, %rdx
    jb      .Lp2_scale_loop
    testq   $2, %r15
    jz      .Lp2_scale_no2
    vmovupd (%rdi,%rbx,8), %xmm4        /* elements nl4, nl4+1 */
    vmulpd  %xmm14, %xmm4, %xmm4
    vmovupd %xmm4, (%rdi,%rbx,8)
.Lp2_scale_no2:
    testq   $1, %r15
    jz      .Lp2_scale_no1
    vmovsd  -8(%rdi,%r15,8), %xmm4      /* element nl-1 */
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, -8(%rdi,%r15,8)
.Lp2_scale_no1:

    /* (b) for k in 0..nj-1: D[i][:] += tmp[i][k] * C[k][:] */
    xorl    %ecx, %ecx                  /* k = 0 */
    movq    %r9, %r11                   /* r11 = &C[k][0] */
    jmp     .Lp2_k_test
.Lp2_k_loop:
    vbroadcastsd (%rsi,%rcx,8), %ymm3   /* t = tmp[i][k], all lanes + xmm3 low */
    xorl    %edx, %edx                  /* j = 0 */
    jmp     .Lp2_j_test
.Lp2_j_loop:
    vmovupd (%r11,%rdx,8), %ymm4        /* C[k][j..j+3] */
    vmulpd  %ymm3, %ymm4, %ymm4         /* t * C        */
    vmovupd (%rdi,%rdx,8), %ymm5        /* D[i][j..j+3] */
    vaddpd  %ymm4, %ymm5, %ymm5         /* D + t*C      */
    vmovupd %ymm5, (%rdi,%rdx,8)
    addq    $4, %rdx
.Lp2_j_test:
    cmpq    %rbx, %rdx
    jb      .Lp2_j_loop
    testq   $2, %r15
    jz      .Lp2_k_no2
    vmovupd (%r11,%rbx,8), %xmm4        /* 128-bit step at j = nl4 */
    vmulpd  %xmm3, %xmm4, %xmm4
    vmovupd (%rdi,%rbx,8), %xmm5
    vaddpd  %xmm4, %xmm5, %xmm5
    vmovupd %xmm5, (%rdi,%rbx,8)
.Lp2_k_no2:
    testq   $1, %r15
    jz      .Lp2_k_no1
    vmovsd  -8(%r11,%r15,8), %xmm4      /* scalar step at j = nl-1 */
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  -8(%rdi,%r15,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, -8(%rdi,%r15,8)
.Lp2_k_no1:
    incq    %rcx
    leaq    (%r11,%r15,8), %r11         /* C row += nl */
.Lp2_k_test:
    cmpq    %r13, %rcx                  /* k < nj */
    jb      .Lp2_k_loop

    incq    %rax
    leaq    (%rsi,%r13,8), %rsi         /* tmp row += nj */
    leaq    (%rdi,%r15,8), %rdi         /* D row   += nl */
.Lp2_i_test:
    cmpq    %r12, %rax
    jb      .Lp2_i_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
