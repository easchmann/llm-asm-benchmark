/* gemm.S - C = beta*C + alpha*A*B, row-major, AVX vectorized over columns */
    .text
    .globl  gemm
    .type   gemm, @function

/* void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
 * rcx = C, r8 = A, r9 = B
 */
gemm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    vbroadcastsd %xmm0, %ymm0      /* ymm0 = alpha in all 4 lanes */
    vbroadcastsd %xmm1, %ymm1      /* ymm1 = beta  in all 4 lanes */

    movq    %rsi, %r13
    andq    $-4, %r13              /* r13 = nj rounded down to multiple of 4 */

    xorq    %r10, %r10             /* r10 = i = 0 */
    testq   %rdi, %rdi
    jle     .Ldone

.Li_loop:
    /* r11 = C row pointer = C + i*nj */
    movq    %r10, %rax
    imulq   %rsi, %rax
    leaq    (%rcx,%rax,8), %r11
    /* r14 = A row pointer = A + i*nk */
    movq    %r10, %rax
    imulq   %rdx, %rax
    leaq    (%r8,%rax,8), %r14

    /* ---- scale C row i by beta ---- */
    xorq    %r12, %r12             /* j = 0 */
.Lscale_vec:
    cmpq    %r13, %r12
    jge     .Lscale_scalar
    vmovupd (%r11,%r12,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%r12,8)
    addq    $4, %r12
    jmp     .Lscale_vec
.Lscale_scalar:
    cmpq    %rsi, %r12
    jge     .Lscale_done
    vmovsd  (%r11,%r12,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%r12,8)
    addq    $1, %r12
    jmp     .Lscale_scalar
.Lscale_done:

    /* ---- accumulate over k: C[i][j] += alpha*A[i][k]*B[k][j] ---- */
    xorq    %r15, %r15             /* r15 = k = 0 */
    testq   %rdx, %rdx
    jle     .Lk_done
.Lk_loop:
    /* ymm2/xmm2 = alpha * A[i*nk + k] (broadcast) */
    vmovsd  (%r14,%r15,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2
    /* rbx = B row pointer = B + k*nj */
    movq    %r15, %rax
    imulq   %rsi, %rax
    leaq    (%r9,%rax,8), %rbx

    xorq    %r12, %r12             /* j = 0 */
.Lkj_vec:
    cmpq    %r13, %r12
    jge     .Lkj_scalar
    vmovupd (%rbx,%r12,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3    /* alpha*A[i][k] * B[k][j..j+3] */
    vmovupd (%r11,%r12,8), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%r12,8)
    addq    $4, %r12
    jmp     .Lkj_vec
.Lkj_scalar:
    cmpq    %rsi, %r12
    jge     .Lkj_done
    vmovsd  (%rbx,%r12,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vmovsd  (%r11,%r12,8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%r12,8)
    addq    $1, %r12
    jmp     .Lkj_scalar
.Lkj_done:
    addq    $1, %r15
    cmpq    %rdx, %r15
    jl      .Lk_loop
.Lk_done:

    addq    $1, %r10
    cmpq    %rdi, %r10
    jl      .Li_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
