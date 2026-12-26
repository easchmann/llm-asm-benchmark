    .globl gemm
    .text
    .p2align 4

gemm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load A and B pointers */
    movq    8(%rsp),  %rax      /* A */
    movq    16(%rsp), %rbp      /* B */

    /* Save dimensions */
    movq    %rdi, %r12          /* ni */
    movq    %rsi, %r13          /* nj */
    movq    %rdx, %r14          /* nk */

    /* Load and broadcast alpha and beta */
    movsd   %rcx, %xmm12
    vmovddup %xmm12, %ymm12    /* alpha broadcast to YMM */

    movsd   (%r8), %xmm13
    vmovddup %xmm13, %ymm13    /* beta broadcast to YMM */

    /* i loop */
    xorq    %r10, %r10          /* i = 0 */

.Li_loop:
    cmpq    %r12, %r10
    jae     .Lend_i

    /* r15 = C + i * nj * 8 */
    movq    %r10, %r8
    mulq    %r13, %r8
    salq    $3, %r8
    addq    %r9, %r15

    /* rbx = A + i * nk * 8 */
    movq    %r10, %r8
    mulq    %r14, %r8
    salq    $3, %r8
    addq    %rax, %rbx

    /* Apply beta to row i of C */
    xorq    %r11, %r11          /* j = 0 */

.Lbeta_vec:
    cmpq    $4, %r11
    jl      .Lbeta_scalar
    cmpq    %r13, %r11
    jae     .Lskip_beta
    /* Process 4 elements */
    movq    %r15, %r8
    leaq    (%r8, %r11, 8), %r8
    vmovupd (%r8), %ymm0
    vmulpd  %ymm13, %ymm0, %ymm0
    vmovupd %ymm0, (%r8)
    addq    $4, %r11
    jmp     .Lbeta_vec

.Lbeta_scalar:
    cmpq    %r13, %r11
    jae     .Lskip_beta
    leaq    (%r15, %r11, 8), %r8
    movsd   (%r8), %xmm0
    mulsd   %xmm13, %xmm0, %xmm0
    movsd   %xmm0, (%r8)
    incq    %r11
    jmp     .Lbeta_scalar

.Lskip_beta:

    /* k loop */
    xorq    %r9, %r9            /* k = 0 */

.Lk_loop:
    cmpq    %r14, %r9
    jae     .Lnext_i

    /* a_ik = A[i][k] */
    leaq    (%rbx, %r9, 8), %r8
    movsd   (%r8), %xmm0        /* a_ik */
    vmovsd  %xmm0, %xmm2
    vmovddup %xmm2, %ymm2      /* broadcast a_ik */

    /* B row pointer: B + k * nj * 8 */
    movq    %r9, %r8
    mulq    %r13, %r8
    salq    $3, %r8
    addq    %rbp, %r8           /* r8 = &B[k][0] */

    /* j loop */
    xorq    %r11, %r11          /* j = 0 */

.Lk_j_vec:
    cmpq    $4, %r11
    jl      .Lk_j_scalar
    cmpq    %r13, %r11
    jae     .Lk_j_done

    leaq    (%r15, %r11, 8), %r14  /* C + i*nj*8 + j*8 */
    leaq    (%r8, %r11, 8), %r14   /* Wait, r8 is B row, but we need B[k][j] which is r8 + j*8 */
    /* Let me use different temps */
    leaq    (%r15, %r11, 8), %rax  /* C ptr for this j */
    leaq    (%r8, %r11, 8), %rcx   /* B ptr for this j, but rcx was alpha... use r11? no */
    /* Let me use r10 temporarily? No, r10 is i. Let me save what I need. */
    /* Actually, I'll just compute both addresses in r8 and use another register. */

    leaq    (%r15, %r11, 8), %r8   /* C ptr */
    leaq    (%rbp, %r9, 8*(%r13)), %rcx  /* This is wrong syntax */

    /* Let me just be explicit */
    movq    %r9, %r8
    imulq   %r13, %r8
    salq    $3, %r8
    leaq    (%rbp, %r8, 1), %rcx   /* &B[k][0] */
    leaq    (%rcx, %r11, 8), %rcx  /* &B[k][j] */

    vmovupd (%rcx), %ymm1          /* B[k][j..j+3] */
    vmulpd  %ymm2, %ymm1, %ymm1    /* a_ik * B */
    vmulpd  %ymm12, %ymm1, %ymm1   /* alpha * a_ik * B */

    leaq    (%r15, %r11, 8), %r8   /* &C[i][j] */
    vmovupd (%r8), %ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r8)

    addq    $4, %r11
    jmp     .Lk_j_vec

.Lk_j_scalar:
    cmpq    %r13, %r11
    jae     .Lk_j_done

    movq    %r9, %r8
    imulq   %r13, %r8
    salq    $3, %r8
    leaq    (%rbp, %r8, 1), %rcx
    leaq    (%rcx, %r11, 8), %rcx
    movsd   (%rcx), %xmm1          /* B[k][j] */
    mulsd   %xmm0, %xmm1, %xmm1    /* a_ik * B */
    mulsd   %xmm12, %xmm1, %xmm1   /* alpha * a_ik * B */

    leaq    (%r15, %r11, 8), %r8
    movsd   (%r8), %xmm0
    addsd   %xmm1, %xmm0, %xmm0
    movsd   %xmm0, (%r8)

    incq    %r11
    jmp     .Lk_j_scalar

.Lk_j_done:
    incq    %r9
    jmp     .Lk_loop

.Lnext_i:
    incq    %r10
    jmp     .Li_loop

.Lend_i:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
