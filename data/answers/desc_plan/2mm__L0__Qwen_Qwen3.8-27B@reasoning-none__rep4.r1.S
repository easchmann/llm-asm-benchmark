.file "mm2.s"
.text
.globl mm2
.type mm2, @function

/*
 * void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
 *          double *tmp, const double *A, const double *B, const double *C,
 *          double *D);
 */
mm2:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    subq    $16, %rsp

    /*
     * System V AMD64 ABI argument mapping:
     *   1: ni     -> %rdi
     *   2: nj     -> %rsi
     *   3: nk     -> %rdx
     *   4: nl     -> %rcx
     *   5: alpha  -> %xmm0
     *   6: beta   -> %xmm1
     *   7: tmp    -> %r8
     *   8: A      -> %r9
     *   9: B      -> 8(%rsp)   [before prologue pushes]
     *   10: C     -> 16(%rsp)  [before prologue pushes]
     *   11: D     -> 24(%rsp)  [before prologue pushes]
     *
     * After 7 pushes (56 bytes), the stack args are at:
     *   8+56  = 64(%rsp)  -> B
     *   16+56 = 72(%rsp)  -> C
     *   24+56 = 80(%rsp)  -> D
     */

    movq    %rdi, %r12          /* r12 = ni */
    movq    %rsi, %r13          /* r13 = nj */
    movq    %rdx, %r14          /* r14 = nk */
    movq    %rcx, %r15          /* r15 = nl */
    movq    %r8,  %r10          /* r10 = tmp */
    movq    %r9,  %r11          /* r11 = A   */

    movapd  %xmm0, %xmm6        /* xmm6 = alpha */
    movapd  %xmm1, %xmm7        /* xmm7 = beta  */

    /* rsi = B base */
    movq    64(%rsp), %rsi
    /* rdx = C base */
    movq    72(%rsp), %rdx
    /* rbx = D base */
    movq    80(%rsp), %rbx

    /* rax = A base = r11 */
    /* r10 = tmp base */

    /* ==================== Phase 1: tmp = alpha * A * B ==================== */
    /*
     * for i in [0, ni):
     *   for j in [0, nj):
     *     tmp[i*nj+j] = sum_{k=0}^{nk-1} alpha * A[i*nk+k] * B[k*nj+j]
     */
    xorq    %r14, %r14
.Lphase1_i:
    /* A_row = A + i * nk * 8 */
    movq    %r12, %rax
    imulq   %r14, %rax
    salq    $3, %rax
    leaq    (%r11, %rax), %rax      /* rax = A + i*nk*8 */

    /* tmp_row = tmp + i * nj * 8 */
    movq    %r12, %rcx
    imulq   %r14, %rcx
    salq    $3, %rcx
    leaq    (%r10, %rcx), %rcx      /* rcx = tmp + i*nj*8 */

    /* j loop */
    xorq    %r15, %r15
.Lphase1_j:
    /* Initialize accumulator */
    xorpd   %xmm0, %xmm0

    /* B_col = B + j * 8 */
    movq    %r15, %r8
    salq    $3, %r8
    leaq    (%rsi, %r8), %r8        /* r8 = B + j*8 */

    /* k loop: accumulate alpha * A[i*nk+k] * B[k*nj+j] */
    xorq    %rdx, %rdx
.Lphase1_k:
    /* A[i*nk+k] */
    leaq    (%rax, %rdx, 8), %r11
    movsd   (%r11), %xmm1

    /* B[k*nj+j] = r8 + k*nj*8 */
    movq    %r13, %r11
    imulq   %rdx, %r11
    salq    $3, %r11
    leaq    (%r8, %r11), %r11
    movsd   (%r11), %xmm2

    /* xmm1 = A * B */
    mulsd   %xmm2, %xmm1
    /* xmm1 = A * B * alpha */
    mulsd   %xmm6, %xmm1
    /* acc += A * B * alpha */
    addsd   %xmm1, %xmm0

    incq    %rdx
    cmpq    %r14, %rdx
    jl      .Lphase1_k

    /* Store to tmp[i*nj+j] = rcx + j*8 */
    leaq    (%rcx, %r15, 8), %r11
    movsd   %xmm0, (%r11)

    incq    %r15
    cmpq    %r13, %r15
    jl      .Lphase1_j

    incq    %r14
    cmpq    %r12, %r14
    jl      .Lphase1_i

    /* ==================== Phase 2: D = beta*D + tmp * C ==================== */
    /*
     * for i in [0, ni):
     *   for j in [0, nl):
     *     D[i*nl+j] *= beta
     *     for k in [0, nj):
     *       D[i*nl+j] += tmp[i*nj+k] * C[k*nl+j]
     */
    xorq    %r14, %r14
.Lphase2_i:
    /* tmp_row = tmp + i * nj * 8 */
    movq    %r12, %rax
    imulq   %r14, %rax
    salq    $3, %rax
    leaq    (%r10, %rax), %rax      /* rax = tmp + i*nj*8 */

    /* D_row = D + i * nl * 8 */
    movq    %r12, %rcx
    imulq   %r14, %rcx
    salq    $3, %rcx
    leaq    (%rbx, %rcx), %rcx      /* rcx = D + i*nl*8 */

    /* j loop over nl */
    xorq    %r15, %r15
.Lphase2_j:
    /* Load D[i*nl+j] and multiply by beta */
    leaq    (%rcx, %r15, 8), %r11
    movsd   (%r11), %xmm0
    mulsd   %xmm7, %xmm0

    /* C_col = C + j * 8 */
    movq    %r15, %r8
    salq    $3, %r8
    leaq    (%rdx, %r8), %r8        /* r8 = C + j*8 */

    /* k loop: D += tmp[i*nj+k] * C[k*nl+j] */
    xorq    %rdx, %rdx
.Lphase2_k:
    /* tmp[i*nj+k] */
    leaq    (%rax, %rdx, 8), %r11
    movsd   (%r11), %xmm1

    /* C[k*nl+j] = r8 + k*nl*8 */
    movq    %r13, %r11
    imulq   %rdx, %r11
    salq    $3, %r11
    leaq    (%r8, %r11), %r11
    movsd   (%r11), %xmm2

    /* xmm1 = tmp * C */
    mulsd   %xmm2, %xmm1
    /* D += tmp * C */
    addsd   %xmm1, %xmm0

    incq    %rdx
    cmpq    %r13, %rdx
    jl      .Lphase2_k

    /* Store back to D[i*nl+j] */
    leaq    (%rcx, %r15, 8), %r11
    movsd   %xmm0, (%r11)

    incq    %r15
    cmpq    %r15, %r15  /* noop, keep flags clean */
    cmpq    %r15, %r13
    jl      .Lphase2_j

    incq    %r14
    cmpq    %r14, %r12
    jl      .Lphase2_i

    /* ==================== Epilogue ==================== */
    addq    $16, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
