    .text
    .globl mm2
    .type mm2, @function
mm2:
    /*
     * void mm2(long ni, long nj, long nk, long nl,
     *          double alpha, double beta,
     *          double *tmp, const double *A, const double *B,
     *          const double *C, double *D)
     *
     * System V ABI: rdi=ni, rsi=nj, rdx=nk, rcx=nl,
     *               xmm0=alpha, xmm1=beta,
     *               stack: tmp, A, B, C, D
     */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp          /* alignment */

    /* Save params */
    movq    %rdi, %r10        /* r10 = ni */
    movq    %rsi, %r11        /* r11 = nj */
    movq    %rdx, %r12        /* r12 = nk */
    movq    %rcx, %r13        /* r13 = nl */

    /* Stack layout after 6 pushes + subq $8:
     * 0(%rsp) = alignment
     * 8(%rsp) = tmp
     * 16(%rsp) = A
     * 24(%rsp) = B
     * 32(%rsp) = C
     * 40(%rsp) = D
     */
    movq    8(%rsp), %r8       /* r8  = tmp */
    movq    16(%rsp), %r9      /* r9  = A */
    movq    24(%rsp), %r14     /* r14 = B */
    movq    32(%rsp), %r15     /* r15 = C */
    movq    40(%rsp), %rbx     /* rbx = D */

    vbroadcastsd %xmm0, %ymm13   /* alpha x 4 */
    vbroadcastsd %xmm1, %ymm14   /* beta  x 4 */

    /* ===== Stage 1: tmp = alpha * A * B ===== */
    xorq    %rax, %rax
.L1_i:
    cmpq    %r10, %rax
    jge     .L2_start

    /* &A[i*nk] */
    movq    %rax, %rdx
    imulq   %r12, %rdx
    leaq    (%r9,%rdx,8), %rdi   /* rdi = &A[i,0] */

    /* &tmp[i*nj] */
    movq    %rax, %rdx
    imulq   %r11, %rdx
    leaq    (%r8,%rdx,8), %rsi   /* rsi = &tmp[i,0] */

    xorq    %rdx, %rdx           /* rdx = j */
.L1_j:
    cmpq    %r11, %rdx
    jge     .L1_i_next

    /* remaining = nj - j */
    movq    %r11, %rcx
    subq    %rdx, %rcx

    /* Try 4-wide */
    cmpq    $4, %rcx
    jl      .L1_tail

    /* vectorized inner loop over k */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rbp, %rbp
.L1_k:
    cmpq    %r12, %rbp
    jge     .L1_k_done

    /* &B[k*nj + j] */
    movq    %rbp, %rcx
    imulq   %r11, %rcx
    leaq    (%r14,%rcx,8), %rcx  /* rcx = &B[k,0] */

    vbroadcastsd (%rdi,%rbp,8), %ymm2   /* A[i,k] x 4 */
    vmovupd (%rcx,%rdx,8), %ymm3        /* B[k,j..j+3] */
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    incq    %rbp
    jmp     .L1_k
.L1_k_done:
    vmulpd  %ymm13, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%rdx,8)

    addq    $4, %rdx
    jmp     .L1_j

.L1_tail:
    /* scalar tail */
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rbp, %rbp
.L1_tail_k:
    cmpq    %r12, %rbp
    jge     .L1_tail_k_done

    /* &B[k*nj + j] */
    movq    %rbp, %rcx
    imulq   %r11, %rcx
    leaq    (%r14,%rcx,8), %rcx  /* rcx = &B[k,0] */

    vmovsd  (%rdi,%rbp,8), %xmm2    /* A[i,k] */
    vmulsd  (%rcx,%rdx,8), %xmm2, %xmm2  /* * B[k,j] */
    vaddsd  %xmm0, %xmm2, %xmm0

    incq    %rbp
    jmp     .L1_tail_k
.L1_tail_k_done:
    vmulsd  %xmm13, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%rdx,8)

    incq    %rdx
    jmp     .L1_j

.L1_i_next:
    incq    %rax
    jmp     .L1_i

    /* ===== Stage 2: D = tmp * C + beta * D ===== */
.L2_start:
    xorq    %rax, %rax
.L2_i:
    cmpq    %r10, %rax
    jge     .L_done

    /* &tmp[i*nj] */
    movq    %rax, %rdx
    imulq   %r11, %rdx
    leaq    (%r8,%rdx,8), %rsi   /* rsi = &tmp[i,0] */

    /* &D[i*nl] */
    movq    %rax, %rdx
    imulq   %r13, %rdx
    leaq    (%rbx,%rdx,8), %rdi  /* rdi = &D[i,0] */

    xorq    %rdx, %rdx           /* rdx = l */
.L2_l:
    cmpq    %r13, %rdx
    jge     .L2_i_next

    /* remaining = nl - l */
    movq    %r13, %rcx
    subq    %rdx, %rcx

    /* Try 4-wide */
    cmpq    $4, %rcx
    jl      .L2_tail

    /* vectorized inner loop over j */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rbp, %rbp
.L2_j:
    cmpq    %r11, %rbp
    jge     .L2_j_done

    /* &C[j*nl + l] */
    movq    %rbp, %rcx
    imulq   %r13, %rcx
    leaq    (%r15,%rcx,8), %rcx  /* rcx = &C[j,0] */

    vbroadcastsd (%rsi,%rbp,8), %ymm2   /* tmp[i,j] x 4 */
    vmovupd (%rcx,%rdx,8), %ymm3        /* C[j,l..l+3] */
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    incq    %rbp
    jmp     .L2_j
.L2_j_done:
    vmovupd (%rdi,%rdx,8), %ymm1    /* D[i,l..l+3] */
    vmulpd  %ymm14, %ymm1, %ymm1   /* * beta */
    vaddpd  %ymm0, %ymm1, %ymm0
    vmovupd %ymm0, (%rdi,%rdx,8)

    addq    $4, %rdx
    jmp     .L2_l

.L2_tail:
    /* scalar tail */
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rbp, %rbp
.L2_tail_j:
    cmpq    %r11, %rbp
    jge     .L2_tail_j_done

    /* &C[j*nl + l] */
    movq    %rbp, %rcx
    imulq   %r13, %rcx
    leaq    (%r15,%rcx,8), %rcx  /* rcx = &C[j,0] */

    vmovsd  (%rsi,%rbp,8), %xmm2    /* tmp[i,j] */
    vmulsd  (%rcx,%rdx,8), %xmm2, %xmm2  /* * C[j,l] */
    vaddsd  %xmm0, %xmm2, %xmm0

    incq    %rbp
    jmp     .L2_tail_j
.L2_tail_j_done:
    vmovsd  (%rdi,%rdx,8), %xmm1    /* D[i,l] */
    vmulsd  %xmm14, %xmm1, %xmm1   /* * beta */
    vaddsd  %xmm0, %xmm1, %xmm0
    vmovsd  %xmm0, (%rdi,%rdx,8)

    incq    %rdx
    jmp     .L2_l

.L2_i_next:
    incq    %rax
    jmp     .L2_i

.L_done:
    vzeroupper

    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm2, .-mm2
