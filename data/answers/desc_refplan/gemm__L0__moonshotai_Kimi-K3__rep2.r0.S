/* gemm: C = alpha * A * B + beta * C, row-major matrices.
 *
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * System V: ni=rdi, nj=rsi, nk=rdx, C=rcx, A=r8, B=r9,
 *           alpha=xmm0, beta=xmm1.
 *
 * Register use inside:
 *   rbx = nj & -4 (end of 4-wide vector part over columns), callee-saved
 *   rcx = current C row pointer, advances by 8*nj per row
 *   r8  = current A row pointer, advances by 8*nk per row
 *   r10 = current B row pointer (row k), advances by 8*nj per k
 *   r11 = k, rax = j
 *   ymm5 = beta broadcast to 4 lanes (xmm1 kept for scalar muls)
 *   ymm2 = broadcast(alpha * A[i][k]) (low xmm2 also used for scalar muls)
 *   ymm3/ymm4 = temporaries
 */

    .text
    .globl  gemm
    .type   gemm, @function

gemm:
    pushq   %rbx
    movq    %rsi, %rbx
    andq    $-4, %rbx               /* rbx = nj rounded down to a multiple of 4 */

    /* ymm5 = broadcast(beta) */
    vunpcklpd %xmm1, %xmm1, %xmm5   /* xmm5 = [beta, beta] */
    vinsertf128 $1, %xmm5, %ymm5, %ymm5

.Lrow_loop:                         /* rdi rows remaining */
    /* ---- scale C[i][0..nj) by beta ---- */
    xorq    %rax, %rax              /* j = 0 */
.Lscale_vec:
    cmpq    %rbx, %rax              /* while j < nj & -4 */
    jae     .Lscale_scalar
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lscale_vec
.Lscale_scalar:
    cmpq    %rsi, %rax              /* while j < nj */
    jae     .Lk_setup
    vmovsd  (%rcx,%rax,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3     /* C[i][j] = beta * C[i][j] */
    vmovsd  %xmm3, (%rcx,%rax,8)
    addq    $1, %rax
    jmp     .Lscale_scalar

    /* ---- accumulate alpha * A[i][k] * B[k][j] for k = 0 .. nk-1 ---- */
.Lk_setup:
    xorq    %r11, %r11              /* k = 0 */
    movq    %r9, %r10               /* r10 = &B[0][0] */
.Lk_loop:
    cmpq    %rdx, %r11              /* while k < nk */
    jae     .Lrow_done

    /* ymm2 = broadcast(alpha * A[i][k]) */
    vmulsd  (%r8,%r11,8), %xmm0, %xmm2
    vunpcklpd %xmm2, %xmm2, %xmm2
    vinsertf128 $1, %xmm2, %ymm2, %ymm2

    xorq    %rax, %rax              /* j = 0 */
.Lk_vec:
    cmpq    %rbx, %rax              /* while j < nj & -4 */
    jae     .Lk_scalar
    vmovupd (%r10,%rax,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3     /* s * B[k][j..j+3] */
    vaddpd  (%rcx,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lk_vec
.Lk_scalar:
    cmpq    %rsi, %rax              /* while j < nj */
    jae     .Lk_next
    vmovsd  (%r10,%rax,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3     /* low lane of xmm2 still holds s */
    vaddsd  (%rcx,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    addq    $1, %rax
    jmp     .Lk_scalar
.Lk_next:
    leaq    (%r10,%rsi,8), %r10     /* r10 = next row of B */
    addq    $1, %r11
    jmp     .Lk_loop

.Lrow_done:
    leaq    (%rcx,%rsi,8), %rcx     /* rcx = next row of C */
    leaq    (%r8,%rdx,8), %r8       /* r8  = next row of A */
    decq    %rdi
    jne     .Lrow_loop

    popq    %rbx
    vzeroupper
    ret

    .size   gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
