    .text
    .globl mm2
    .p2align 4

/*
  void mm2(long ni, long nj, long nk, long nl,
           double alpha, double beta,
           double *tmp, const double *A, const double *B, const double *C, double *D);
  D = alpha*(A*B)*C + beta*D ; row-major ; tmp scratch (ni x nj).
  AVX 256-bit splat for alpha/beta; scalar FMA for dot products.
*/
mm2:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    /* locals: 0=strideA 8=strideBT 16=strideCD 24=ni 32=nj 40=nk 48=nl */
    movq    %rdi, 24(%rsp)      /* ni */
    movq    %rsi, 32(%rsp)      /* nj */
    movq    %rdx, 40(%rsp)      /* nk */
    movq    %rcx, 48(%rsp)      /* nl */

    /* pointer args (old rsp = %rsp+64) */
    movq    72(%rsp),  %rbp     /* tmp */
    movq    80(%rsp),  %rbx     /* A   */
    movq    88(%rsp),  %r11      /* B   */
    movq    96(%rsp),  %r10      /* C   */
    movq    104(%rsp), %r9       /* D   */

    /* alpha -> ymm2, beta -> ymm3 */
    vshufpd $0x44, %xmm0, %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm2, %ymm2
    vshufpd $0x44, %xmm1, %xmm1, %xmm1
    vinsertf128 $1, %xmm1, %ymm3, %ymm3

    /* strides (bytes) */
    movq    40(%rsp), %rax
    shlq    $3, %rax
    movq    %rax, 0(%rsp)       /* strideA = nk*8 */
    movq    32(%rsp), %rax
    shlq    $3, %rax
    movq    %rax, 8(%rsp)       /* strideBT = nj*8 */
    movq    48(%rsp), %rax
    shlq    $3, %rax
    movq    %rax, 16(%rsp)      /* strideCD = nl*8 */

    /* ============ STEP 1: tmp = A*B (unscaled) ============ */
    movq    24(%rsp), %r15      /* ni */
    testq   %r15, %r15
    jle     .L_step2

    movq    $0, %rcx            /* i */
.L_i1:
    movq    %rcx, %rax
    movq    40(%rsp), %rdx      /* nk */
    imulq   %rdx, %rax
    shlq    $3, %rax
    lea     (%rbx, %rax), %r8   /* rowA */

    movq    %rcx, %rax
    movq    32(%rsp), %rdx      /* nj */
    imulq   %rdx, %rax
    shlq    $3, %rax
    lea     (%rbp, %rax), %r10  /* rowT (C base r10 overwritten; C not needed in step1) */

    movq    32(%rsp), %r14      /* nj */
    testq   %r14, %r14
    jle     .L_nexti1
    movq    $0, %rax            /* j */
.L_j1:
    vxorpd  %xmm0, %xmm0, %xmm0 /* acc */
    movq    %r8, %r12           /* pA = rowA */
    movq    %rax, %rdx          /* j */
    shlq    $3, %rdx
    lea     (%r11, %rdx), %r13  /* pBcol = B + j*8 */

    movq    40(%rsp), %r14      /* nk = bound_k */
    testq   %r14, %r14
    jle     .L_store1
    movq    $0, %rdx            /* k */
.L_k1:
    movsd   (%r12), %xmm0
    movsd   (%r13), %xmm1
    vfmadd213sd %xmm1, %xmm0, %xmm0
    addq    $8, %r12
    movq    8(%rsp), %rax
    addq    %rax, %r13
    incq    %rdx
    cmpq    %r14, %rdx
    jl      .L_k1
.L_store1:
    movsd   %xmm0, (%r10)
    addq    $8, %r10

    incq    %rax
    movq    32(%rsp), %rdx      /* nj */
    cmpq    %rdx, %rax
    jl      .L_j1

.L_nexti1:
    incq    %rcx
    movq    24(%rsp), %rax      /* ni */
    cmpq    %rax, %rcx
    jl      .L_i1

    /* ============ STEP 2: D = alpha*(tmp*C) + beta*D ============ */
.L_step2:
    movq    24(%rsp), %r15      /* ni */
    testq   %r15, %r15
    jle     .L_done

    movq    $0, %rcx            /* i */
.L_i2:
    movq    %rcx, %rax
    movq    32(%rsp), %rdx      /* nj */
    imulq   %rdx, %rax
    shlq    $3, %rax
    lea     (%rbp, %rax), %r10  /* rowT */

    movq    %rcx, %rax
    movq    48(%rsp), %rdx      /* nl */
    imulq   %rdx, %rax
    shlq    $3, %rax
    lea     (%r9, %rax), %r12   /* rowD */

    movq    96(%rsp), %r11      /* C base (reload) */
    movq    48(%rsp), %r14      /* nl */
    testq   %r14, %r14
    jle     .L_nexti2
    movq    $0, %rax            /* l */
.L_l2:
    movsd   (%r12), %xmm0       /* old = D[i,l] */
    vxorpd  %xmm1, %xmm1, %xmm1 /* acc */
    movq    %r10, %r8           /* pT = rowT (j=0) */
    movq    %rax, %rdx          /* l */
    shlq    $3, %rdx
    lea     (%r11, %rdx), %r13  /* pCcol = C + l*8 */

    movq    32(%rsp), %r14      /* nj = bound_j */
    testq   %r14, %r14
    jle     .L_fin2
    movq    $0, %rdx            /* j */
.L_j2:
    movsd   (%r8), %xmm1
    movsd   (%r13), %xmm2
    vfmadd213sd %xmm2, %xmm1, %xmm1
    addq    $8, %r8
    movq    16(%rsp), %rax
    addq    %rax, %r13
    incq    %rdx
    cmpq    %r14, %rdx
    jl      .L_j2

.L_fin2:
    vmulsd  %ymm2, %xmm1, %xmm1 /* alpha*acc */
    vmulsd  %ymm3, %xmm0, %xmm0 /* beta*old  */
    vaddsd  %xmm0, %xmm1, %xmm0
    movsd   %xmm0, (%r12)
    addq    $8, %r12

    incq    %rax
    movq    48(%rsp), %rdx      /* nl */
    cmpq    %rdx, %rax
    jl      .L_l2

.L_nexti2:
    incq    %rcx
    movq    24(%rsp), %rax      /* ni */
    cmpq    %rax, %rcx
    jl      .L_i2

.L_done:
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
