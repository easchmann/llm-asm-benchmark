/*
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * Computes C = alpha * A * B + beta * C
 * A: ni x nk row-major, B: nk x nj row-major, C: ni x nj row-major.
 *
 * System V AMD64:
 *   rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
 *   rcx = C, r8 = A, r9 = B
 *
 * Strategy: for each row i, scale C[i][:] by beta, then for each k
 * accumulate (alpha * A[i][k]) * B[k][:] into C[i][:].  The innermost
 * loop over j is vectorized 4 doubles at a time with AVX, with a
 * scalar remainder loop.
 */
    .text
    .globl  gemm
    .type   gemm, @function
gemm:
    pushq   %rbx
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* broadcast beta into all 4 lanes of ymm4 */
    vunpcklpd %xmm1, %xmm1, %xmm4
    vinsertf128 $1, %xmm4, %ymm4, %ymm4

    xorq    %r10, %r10              /* i = 0 */
.L_i_loop:
    cmpq    %rdi, %r10
    jge     .L_done

    /* r11 = Crow = C + i*nj */
    movq    %r10, %rax
    imulq   %rsi, %rax
    leaq    (%rcx,%rax,8), %r11

    /* C[i][j] *= beta for all j */
    xorq    %rbx, %rbx              /* j = 0 */
.L_scale_vec:
    movq    %rsi, %rax
    subq    %rbx, %rax
    cmpq    $4, %rax
    jl      .L_scale_scalar
    vmovupd (%r11,%rbx,8), %ymm2
    vmulpd  %ymm4, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rbx,8)
    addq    $4, %rbx
    jmp     .L_scale_vec
.L_scale_scalar:
    cmpq    %rsi, %rbx
    jge     .L_k_init
    vmovsd  (%r11,%rbx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rbx,8)
    incq    %rbx
    jmp     .L_scale_scalar

.L_k_init:
    /* r13 = Arow = A + i*nk */
    movq    %r10, %rax
    imulq   %rdx, %rax
    leaq    (%r8,%rax,8), %r13

    xorq    %r14, %r14              /* k = 0 */
.L_k_loop:
    cmpq    %rdx, %r14
    jge     .L_next_i

    /* r15 = Brow = B + k*nj */
    movq    %r14, %rax
    imulq   %rsi, %rax
    leaq    (%r9,%rax,8), %r15

    /* a = alpha * A[i][k] in xmm2, broadcast into ymm5 */
    vmovsd  (%r13,%r14,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vunpcklpd %xmm2, %xmm2, %xmm5
    vinsertf128 $1, %xmm5, %ymm5, %ymm5

    /* C[i][j] += a * B[k][j] for all j */
    xorq    %rbx, %rbx              /* j = 0 */
.L_inner_vec:
    movq    %rsi, %rax
    subq    %rbx, %rax
    cmpq    $4, %rax
    jl      .L_inner_scalar
    vmovupd (%r15,%rbx,8), %ymm3    /* B[k][j..j+3] */
    vmulpd  %ymm5, %ymm3, %ymm3     /* a * B[k][j..j+3] */
    vmovupd (%r11,%rbx,8), %ymm6    /* C[i][j..j+3] */
    vaddpd  %ymm6, %ymm3, %ymm3
    vmovupd %ymm3, (%r11,%rbx,8)
    addq    $4, %rbx
    jmp     .L_inner_vec
.L_inner_scalar:
    cmpq    %rsi, %rbx
    jge     .L_next_k
    vmovsd  (%r15,%rbx,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vmovsd  (%r11,%rbx,8), %xmm6
    vaddsd  %xmm6, %xmm3, %xmm3
    vmovsd  %xmm3, (%r11,%rbx,8)
    incq    %rbx
    jmp     .L_inner_scalar

.L_next_k:
    incq    %r14
    jmp     .L_k_loop

.L_next_i:
    incq    %r10
    jmp     .L_i_loop

.L_done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %rbx
    ret
    .size   gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
