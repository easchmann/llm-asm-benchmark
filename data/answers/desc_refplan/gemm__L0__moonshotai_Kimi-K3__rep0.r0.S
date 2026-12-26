/* gemm.S — x86-64, System V ABI, GNU as, AT&T syntax
 *
 * void gemm(long ni, long nj, long nk,
 *           double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * Arguments:  rdi = ni, rsi = nj, rdx = nk,
 *             rcx = C,  r8  = A,  r9  = B,
 *             xmm0 = alpha, xmm1 = beta
 *
 * Register use inside:
 *   rbx  = nj & -4          (end of the vector column range)
 *   rdi  = remaining rows of C (counts down)
 *   rcx  = &C[i][0]         (advances by 8*nj per row)
 *   r8   = &A[i][0]         (advances by 8*nk per row)
 *   r11  = k
 *   r10  = &B[k][0]         (advances by 8*nj per k)
 *   rax  = j (column index)
 *   ymm5 = {beta,beta,beta,beta}
 *   ymm2 = broadcast of alpha*A[i][k]   (xmm2 = scalar value)
 *   ymm3/ymm4 = temporaries
 */
    .text
    .globl  gemm
    .type   gemm, @function
gemm:
    pushq   %rbx
    movq    %rsi, %rbx
    andq    $-4, %rbx               /* rbx = nj rounded down to a multiple of 4 */
    vbroadcastsd %xmm1, %ymm5       /* ymm5 = beta in all four lanes */

    testq   %rdi, %rdi
    jle     .Ldone

.Lrow:
    /* ---------- scale this row of C by beta ---------- */
    xorq    %rax, %rax              /* j = 0 */
.Lscale4:
    cmpq    %rbx, %rax
    jae     .Lscale1
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lscale4
.Lscale1:                           /* leftover columns (nj not a multiple of 4) */
    cmpq    %rsi, %rax
    jae     .Lscaled
    vmovsd  (%rcx,%rax,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    addq    $1, %rax
    jmp     .Lscale1
.Lscaled:

    /* ---------- for each k: C[i][:] += alpha*A[i][k] * B[k][:] ---------- */
    xorq    %r11, %r11              /* k = 0 */
    movq    %r9, %r10               /* r10 = &B[0][0] */
.Lkloop:
    cmpq    %rdx, %r11
    jae     .Lkdone
    vmovsd  (%r8,%r11,8), %xmm2     /* xmm2 = A[i][k] */
    vmulsd  %xmm0, %xmm2, %xmm2     /* xmm2 = s = alpha * A[i][k] */
    vbroadcastsd %xmm2, %ymm2       /* ymm2 = s in all four lanes */

    xorq    %rax, %rax              /* j = 0 */
.Lacc4:
    cmpq    %rbx, %rax
    jae     .Lacc1
    vmovupd (%r10,%rax,8), %ymm3    /* B[k][j..j+3] */
    vmulpd  %ymm2, %ymm3, %ymm3     /* s * B[k][j..j+3] */
    vmovupd (%rcx,%rax,8), %ymm4    /* C[i][j..j+3] */
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lacc4
.Lacc1:                             /* leftover columns */
    cmpq    %rsi, %rax
    jae     .Lknext
    vmovsd  (%r10,%rax,8), %xmm3    /* B[k][j] */
    vmulsd  %xmm2, %xmm3, %xmm3     /* s * B[k][j] */
    vmovsd  (%rcx,%rax,8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)
    addq    $1, %rax
    jmp     .Lacc1
.Lknext:
    leaq    (%r10,%rsi,8), %r10     /* next row of B (8*nj bytes) */
    addq    $1, %r11
    jmp     .Lkloop
.Lkdone:

    leaq    (%rcx,%rsi,8), %rcx     /* next row of C */
    leaq    (%r8,%rdx,8), %r8       /* next row of A */
    subq    $1, %rdi
    jnz     .Lrow

.Ldone:
    vzeroupper
    popq    %rbx
    ret
    .size   gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
