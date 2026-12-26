    .text
    .globl gemm
    .p2align 4

    /*
     * void gemm(long ni, long nj, long nk, double alpha, double beta,
     *           double *C, const double *A, const double *B)
     *
     * System V x86-64 calling convention:
     *   %rdi = ni
     *   %rsi = nj
     *   %rdx = nk
     *   %rcx = alpha
     *   %r8  = beta
     *   %r9  = C
     *   [rsp+16] = A
     *   [rsp+24] = B
     */

gemm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    /* 8 pushes = 64 bytes of stack space for saved regs */

    /* Load A and B pointers from stack */
    movq    64(%rsp), %r12      /* A  */
    movq    72(%rsp), %rbp      /* B  */

    /* Load loop bounds */
    movq    %rdi, %r13          /* ni */
    movq    %rsi, %r14          /* nj */
    movq    %rdx, %r15          /* nk */

    /* Load scalars */
    movsd   %rcx, %xmm12        /* alpha */
    movsd   %r8,  %xmm13        /* beta  */

    /* Broadcast alpha and beta to all 4 lanes for vector ops */
    vmovddup %xmm12, %ymm12
    vmovddup %xmm13, %ymm13

    /* i = 0 */
    xorq    %r10, %r10

.Li_loop:
    cmpq    %r13, %r10
    jge     .Lend_i

    /* Pointers for current row i */
    /* c_row = C + i * nj */
    movq    %r10, %rax
    imulq   %r14, %rax
    salq    $3, %rax
    leaq    (%r9, %rax), %rax   /* %rax = pointer to C[i][0] */

    /* a_row = A + i * nk */
    movq    %r10, %rbx
    imulq   %r15, %rbx
    salq    $3, %rbx
    leaq    (%r12, %rbx), %rbx  /* %rbx = pointer to A[i][0] */

    /* ---- Scale row i of C by beta ---- */
    /* Process 4 doubles at a time with AVX, then handle tail */
    movq    %r14, %r8           /* r8 = nj, for vector loop */
    movq    %rax, %r11          /* r11 = pointer to C[i][j], j=0 */

.Lbeta_vec_loop:
    cmpq    $4, %r8
    jl      .Lbeta_tail
    vmovupd (%r11), %ymm0
    vmulpd  %ymm13, %ymm0, %ymm0
    vmovupd %ymm0, (%r11)
    addq    $32, %r11           /* advance 4 doubles = 32 bytes */
    subq    $4, %r8
    jmp     .Lbeta_vec_loop

.Lbeta_tail:
    testq   %r8, %r8
    je      .Lk_start
    /* r8 is 1, 2, or 3 */
    /* Use scalar or SSE for tail */
    /* For simplicity, use scalar double ops */
    xorq    %r15, %r15          /* temp counter */
.Lbeta_scalar_tail:
    cmpq    %r8, %r15
    jge     .Lk_start
    movsd   (%r11), %xmm0
    mulsd   %xmm13, %xmm0, %xmm0
    movsd   %xmm0, (%r11)
    addq    $8, %r11
    incq    %r15
    jmp     .Lbeta_scalar_tail

.Lk_start:
    /* k = 0 */
    xorq    %r11, %r11

.Lk_loop:
    cmpq    %r15, %r11
    jge     .Lnext_i

    /* a_ik = A[i][k], where %rbx points to A[i][0] */
    /* A[i][k] is at %rbx + k * 8 */
    leaq    (%rbx, %r11, 8), %rax   /* pointer to A[i][k] */
    movsd   (%rax), %xmm14          /* a_ik */

    /* Broadcast a_ik to all 4 lanes */
    vmovddup %xmm14, %ymm14

    /* Compute alpha * a_ik broadcast to ymm */
    vmulpd  %ymm12, %ymm14, %ymm14  /* ymm14 = alpha * a_ik */

    /* Now inner j loop: for each j in 0..nj-1:
     *   C[i][j] += ymm14 * B[k][j]
     * B row k starts at B + k * nj
     */
    movq    %r11, %rax
    imulq   %r14, %rax
    salq    $3, %rax
    leaq    (%rbp, %rax), %rax      /* %rax = pointer to B[k][0] */

    /* c_ptr = pointer to C[i][0] (already computed as old %rax, but we overwrote it)
     * Recompute: C[i][0] = C + i*nj */
    movq    %r10, %rbx
    imulq   %r14, %rbx
    salq    $3, %rbx
    leaq    (%r9, %rbx), %rbx      /* %rbx = pointer to C[i][0] */

    /* j vector loop: process 4 at a time */
    movq    %r14, %r8           /* r8 = nj */
    leaq    (%rax), %r11        /* r11 = pointer to B[k][j], j=0 */
    leaq    (%rbx), %r15        /* r15 = pointer to C[i][j], j=0 */

.Lj_vec_loop:
    cmpq    $4, %r8
    jl      .Lj_tail
    vmovupd (%r11), %ymm0       /* load 4 B values */
    vmulpd  %ymm14, %ymm0, %ymm0 /* ymm0 = (alpha*a_ik) * B[k][j..j+3] */
    vmovupd (%r15), %ymm1       /* load 4 C values */
    vaddpd  %ymm0, %ymm1, %ymm1 /* ymm1 = C + product */
    vmovupd %ymm1, (%r15)       /* store back */
    addq    $32, %r11           /* advance B pointer by 32 bytes */
    addq    $32, %r15           /* advance C pointer by 32 bytes */
    subq    $4, %r8
    jmp     .Lj_vec_loop

.Lj_tail:
    testq   %r8, %r8
    je      .Lk_done
    /* r8 is 1, 2, or 3 remaining elements */
    xorq    %r10, %r10          /* use r10 as counter for tail */
.Lj_scalar_tail:
    cmpq    %r8, %r10
    jge     .Lk_done
    movsd   (%r11), %xmm0       /* B[k][j] */
    mulsd   %xmm14, %xmm0, %xmm0 /* a_ik * B */
    mulsd   %xmm12, %xmm0, %xmm0 /* alpha * a_ik * B */
    movsd   (%r15), %xmm1       /* C[i][j] */
    addsd   %xmm0, %xmm1, %xmm1
    movsd   %xmm1, (%r15)
    addq    $8, %r11
    addq    $8, %r15
    incq    %r10
    jmp     .Lj_scalar_tail

.Lk_done:
    incq    %r11
    jmp     .Lk_loop

.Lnext_i:
    incq    %r10
    jmp     .Li_loop

.Lend_i:
    vzeroupper
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
