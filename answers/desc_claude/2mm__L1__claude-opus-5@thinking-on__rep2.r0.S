/* call-id: 502964 */
/* 2mm:  tmp = alpha*A*B ;  D = beta*D + tmp*C
 *
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * SysV AMD64:
 *   rdi = ni, rsi = nj, rdx = nk, rcx = nl
 *   xmm0 = alpha, xmm1 = beta
 *   r8  = tmp, r9 = A
 *   16(%rbp) = B, 24(%rbp) = C, 32(%rbp) = D   (after push %rbp; mov %rsp,%rbp)
 */

    .text
    .globl  mm2
    .type   mm2, @function
    .align  16
mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $40, %rsp

    /* spill the things we need later */
    movq    %rcx, -48(%rbp)         /* nl    */
    vmovsd  %xmm1, -56(%rbp)        /* beta  */
    movq    %rdi, -64(%rbp)         /* ni    */
    movq    %r8,  -72(%rbp)         /* tmp   */

/* ======================================================================
 *  Phase 1:  tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
 *            (i, k, j order; j vectorised)
 * ====================================================================== */

    movq    %rsi, %r14
    shlq    $3, %r14                /* nj*8  (tmp row stride, B row stride) */
    movq    %rdx, %r15
    shlq    $3, %r15                /* nk*8  (A row stride) */
    movq    16(%rbp), %r10          /* B */
    vbroadcastsd %xmm0, %ymm15      /* alpha broadcast */
    movq    -64(%rbp), %rbx         /* i counter = ni */

.L1i:
    /* ---- zero this tmp row ---- */
    movq    %r8, %rax
    movq    %rsi, %r13
    vxorpd  %ymm0, %ymm0, %ymm0
    subq    $4, %r13
    jb      .L1z_tail
.L1z4:
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    subq    $4, %r13
    jae     .L1z4
.L1z_tail:
    addq    $4, %r13
    jz      .L1z_done
.L1z1:
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax
    decq    %r13
    jnz     .L1z1
.L1z_done:

    /* ---- k loop ---- */
    movq    %rdx, %r11              /* k counter = nk */
    movq    %r10, %r12              /* pB = B */
    movq    %r9,  %r13              /* pA = &A[i][0] */
.L1k:
    vbroadcastsd (%r13), %ymm14
    vmulpd  %ymm15, %ymm14, %ymm14  /* a = alpha * A[i][k] */

    movq    %r8,  %rax              /* pT = &tmp[i][0] */
    movq    %r12, %rcx              /* pB = &B[k][0]   */
    movq    %rsi, %rdi              /* j remaining = nj */

    subq    $8, %rdi
    jb      .L1j4
.L1j8:
    vmovupd (%rcx), %ymm0
    vmovupd 32(%rcx), %ymm1
    vmulpd  %ymm14, %ymm0, %ymm0
    vmulpd  %ymm14, %ymm1, %ymm1
    vaddpd  (%rax), %ymm0, %ymm0
    vaddpd  32(%rax), %ymm1, %ymm1
    vmovupd %ymm0, (%rax)
    vmovupd %ymm1, 32(%rax)
    addq    $64, %rcx
    addq    $64, %rax
    subq    $8, %rdi
    jae     .L1j8
.L1j4:
    addq    $8, %rdi
    cmpq    $4, %rdi
    jb      .L1j1c
    vmovupd (%rcx), %ymm0
    vmulpd  %ymm14, %ymm0, %ymm0
    vaddpd  (%rax), %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    addq    $32, %rcx
    addq    $32, %rax
    subq    $4, %rdi
.L1j1c:
    testq   %rdi, %rdi
    jz      .L1jdone
.L1j1:
    vmovsd  (%rcx), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vaddsd  (%rax), %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)
    addq    $8, %rcx
    addq    $8, %rax
    decq    %rdi
    jnz     .L1j1
.L1jdone:
    addq    %r14, %r12              /* pB += nj  */
    addq    $8, %r13                /* pA += 1   */
    decq    %r11
    jnz     .L1k

    addq    %r14, %r8               /* tmp row += nj */
    addq    %r15, %r9               /* A   row += nk */
    decq    %rbx
    jnz     .L1i

/* ======================================================================
 *  Phase 2:  D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j]
 * ====================================================================== */

    movq    -72(%rbp), %r8          /* tmp base */
    movq    32(%rbp), %r9           /* D        */
    movq    24(%rbp), %r10          /* C        */
    movq    -48(%rbp), %rdx         /* nl       */

    movq    %rdx, %r14
    shlq    $3, %r14                /* nl*8 (D row stride, C row stride) */
    movq    %rsi, %r15
    shlq    $3, %r15                /* nj*8 (tmp row stride) */
    vbroadcastsd -56(%rbp), %ymm15  /* beta broadcast */
    movq    -64(%rbp), %rbx         /* i counter = ni */

.L2i:
    /* ---- D row *= beta ---- */
    movq    %r9, %rax
    movq    %rdx, %rdi
    subq    $4, %rdi
    jb      .L2b_tail
.L2b4:
    vmovupd (%rax), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    subq    $4, %rdi
    jae     .L2b4
.L2b_tail:
    addq    $4, %rdi
    jz      .L2b_done
.L2b1:
    vmovsd  (%rax), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax
    decq    %rdi
    jnz     .L2b1
.L2b_done:

    /* ---- k loop over nj ---- */
    movq    %rsi, %r11              /* k counter = nj */
    movq    %r10, %r12              /* pC = C */
    movq    %r8,  %r13              /* pT = &tmp[i][0] */
.L2k:
    vbroadcastsd (%r13), %ymm14     /* t = tmp[i][k] */

    movq    %r9,  %rax              /* pD = &D[i][0] */
    movq    %r12, %rcx              /* pC = &C[k][0] */
    movq    %rdx, %rdi              /* j remaining = nl */

    subq    $8, %rdi
    jb      .L2j4
.L2j8:
    vmovupd (%rcx), %ymm0
    vmovupd 32(%rcx), %ymm1
    vmulpd  %ymm14, %ymm0, %ymm0
    vmulpd  %ymm14, %ymm1, %ymm1
    vaddpd  (%rax), %ymm0, %ymm0
    vaddpd  32(%rax), %ymm1, %ymm1
    vmovupd %ymm0, (%rax)
    vmovupd %ymm1, 32(%rax)
    addq    $64, %rcx
    addq    $64, %rax
    subq    $8, %rdi
    jae     .L2j8
.L2j4:
    addq    $8, %rdi
    cmpq    $4, %rdi
    jb      .L2j1c
    vmovupd (%rcx), %ymm0
    vmulpd  %ymm14, %ymm0, %ymm0
    vaddpd  (%rax), %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    addq    $32, %rcx
    addq    $32, %rax
    subq    $4, %rdi
.L2j1c:
    testq   %rdi, %rdi
    jz      .L2jdone
.L2j1:
    vmovsd  (%rcx), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vaddsd  (%rax), %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)
    addq    $8, %rcx
    addq    $8, %rax
    decq    %rdi
    jnz     .L2j1
.L2jdone:
    addq    %r14, %r12              /* pC += nl */
    addq    $8, %r13                /* pT += 1  */
    decq    %r11
    jnz     .L2k

    addq    %r15, %r8               /* tmp row += nj */
    addq    %r14, %r9               /* D   row += nl */
    decq    %rbx
    jnz     .L2i

    vzeroupper
    addq    $40, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
