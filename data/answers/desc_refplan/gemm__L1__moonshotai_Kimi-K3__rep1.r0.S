    .text
    .globl  gemm
    .type   gemm, @function

/* void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * System V: ni=rdi, nj=rsi, nk=rdx, C=rcx, A=r8, B=r9,
 *           alpha=xmm0, beta=xmm1.
 *
 * Computations (row-major):
 *   C[i][j]  = beta * C[i][j]
 *   C[i][j] += alpha * A[i][k] * B[k][j]   for k = 0 .. nk-1
 *
 * Register use:
 *   rbx  = nj & -4            (end of the vectorised column range; saved/restored)
 *   rdi  = remaining rows of C
 *   rcx  = pointer to current row of C (advances by 8*nj per row)
 *   r8   = pointer to current row of A (advances by 8*nk per row)
 *   r9   = base of B (constant)
 *   r10  = pointer to row k of B (advances by 8*nj per k)
 *   r11  = k
 *   rax  = column index j
 *   xmm0 = alpha (unchanged), xmm1 = beta (unchanged)
 *   ymm5 = beta broadcast to 4 lanes
 *   ymm2 = alpha * A[i][k] broadcast to 4 lanes (xmm2 = scalar copy)
 *   ymm3, ymm4 = temporaries
 */

gemm:
    pushq   %rbx

    movq    %rsi, %rbx
    andq    $-4, %rbx               /* rbx = nj & -4 */

    vbroadcastsd %xmm1, %ymm5       /* ymm5 = {beta, beta, beta, beta} */

.Lrow_loop:
    /* ---------- scale current row of C by beta ---------- */
    xorq    %rax, %rax              /* j = 0 */
.Lscale_vec:
    cmpq    %rbx, %rax
    jae     .Lscale_vec_done
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lscale_vec
.Lscale_vec_done:
    movq    %rbx, %rax              /* j = rbx : leftover columns */
.Lscale_scalar:
    cmpq    %rsi, %rax
    jae     .Lscale_done
    vmovsd  (%rcx,%rax,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    addq    $1, %rax
    jmp     .Lscale_scalar
.Lscale_done:

    /* ---------- k loop : C[i][:] += alpha*A[i][k] * B[k][:] ---------- */
    xorq    %r11, %r11              /* k = 0 */
    movq    %r9, %r10               /* r10 = &B[0][0] */
.Lk_loop:
    cmpq    %rdx, %r11
    jae     .Lk_done

    vmovsd  (%r8,%r11,8), %xmm2     /* xmm2 = A[i][k] */
    vmulsd  %xmm0, %xmm2, %xmm2     /* xmm2 = alpha * A[i][k] */
    vbroadcastsd %xmm2, %ymm2       /* ymm2 = s broadcast */

    xorq    %rax, %rax              /* j = 0 */
.Lk_vec:
    cmpq    %rbx, %rax
    jae     .Lk_vec_done
    vmovupd (%r10,%rax,8), %ymm3    /* B[k][j..j+3] */
    vmulpd  %ymm2, %ymm3, %ymm3     /* s * B[k][j..j+3] */
    vmovupd (%rcx,%rax,8), %ymm4    /* C[i][j..j+3] */
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lk_vec
.Lk_vec_done:
    movq    %rbx, %rax              /* j = rbx : leftover columns */
.Lk_scalar:
    cmpq    %rsi, %rax
    jae     .Lk_scalar_done
    vmovsd  (%r10,%rax,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vmovsd  (%rcx,%rax,8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)
    addq    $1, %rax
    jmp     .Lk_scalar
.Lk_scalar_done:

    leaq    (%r10,%rsi,8), %r10     /* next row of B: += 8*nj */
    addq    $1, %r11
    jmp     .Lk_loop
.Lk_done:

    leaq    (%rcx,%rsi,8), %rcx     /* next row of C: += 8*nj */
    leaq    (%r8,%rdx,8), %r8       /* next row of A: += 8*nk */
    subq    $1, %rdi                /* ni >= 1, so do-while is safe */
    jne     .Lrow_loop

    popq    %rbx
    vzeroupper
    ret
    .size   gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
