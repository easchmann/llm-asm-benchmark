/*
 * gemm(long ni, long nj, long nk,
 *      double alpha, double beta,
 *      double *C, const double *A, const double *B)
 *
 * C = alpha * A * B + beta * C
 *
 * A : ni x nk, B : nk x nj, C : ni x nj, all row-major.
 *
 * System V AMD64 ABI:
 *   rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
 *   rcx = C, r8 = A, r9 = B
 *
 * Registers used:
 *   rdi  = rows of C still to do
 *   rcx  = pointer to the current row of C   (advances by 8*nj)
 *   r8   = pointer to the current row of A   (advances by 8*nk)
 *   r9   = base of B (constant)
 *   r10  = pointer to the current row of B   (advances by 8*nj per k)
 *   r11  = k
 *   rax  = column index j
 *   rbx  = nj & ~3  (end of the 4-wide vector part)   [callee-saved]
 *   ymm5 = beta broadcast, ymm2 = alpha*A[i][k] broadcast
 *   ymm3/ymm4 (+ xmm variants) = temporaries
 */

    .text
    .globl  gemm
    .type   gemm, @function
    .p2align 4
gemm:
    pushq   %rbx

    movq    %rsi, %rbx
    andq    $-4, %rbx                 /* rbx = nj & ~3 */

    vbroadcastsd %xmm1, %ymm5         /* ymm5 = beta  (all four lanes) */

    .p2align 4
.Lrow:
    /* ---------- C[i][:] *= beta ---------- */
    xorl    %eax, %eax                /* j = 0 */
.Lbeta_vec:
    cmpq    %rbx, %rax
    jge     .Lbeta_scal
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lbeta_vec

.Lbeta_scal:
    cmpq    %rsi, %rax
    jge     .Lbeta_done
    vmovsd  (%rcx,%rax,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lbeta_scal
.Lbeta_done:

    /* ---------- C[i][:] += alpha * A[i][k] * B[k][:] ---------- */
    xorl    %r11d, %r11d              /* k = 0 */
    movq    %r9, %r10                 /* r10 = row k of B (starts at B) */
    .p2align 4
.Lk:
    vmovsd  (%r8,%r11,8), %xmm3       /* A[i][k] */
    vmulsd  %xmm0, %xmm3, %xmm3       /* s = alpha * A[i][k] */
    vbroadcastsd %xmm3, %ymm2         /* broadcast s */

    xorl    %eax, %eax                /* j = 0 */
.Lacc_vec:
    cmpq    %rbx, %rax
    jge     .Lacc_scal
    vmovupd (%r10,%rax,8), %ymm3      /* B[k][j..j+3] */
    vmulpd  %ymm2, %ymm3, %ymm3       /* s * B */
    vmovupd (%rcx,%rax,8), %ymm4      /* C[i][j..j+3] */
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lacc_vec

.Lacc_scal:
    cmpq    %rsi, %rax
    jge     .Lk_next
    vmovsd  (%r10,%rax,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vmovsd  (%rcx,%rax,8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lacc_scal

.Lk_next:
    leaq    (%r10,%rsi,8), %r10       /* next row of B */
    incq    %r11
    cmpq    %rdx, %r11
    jl      .Lk

    /* ---------- next row of C and A ---------- */
    leaq    (%rcx,%rsi,8), %rcx       /* C row += nj elements */
    leaq    (%r8,%rdx,8), %r8         /* A row += nk elements */
    decq    %rdi
    jg      .Lrow

    vzeroupper
    popq    %rbx
    ret

    .size   gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
