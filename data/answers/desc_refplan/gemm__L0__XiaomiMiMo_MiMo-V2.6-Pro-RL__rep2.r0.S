/*
 * gemm.S
 *
 * void gemm(long ni, long nj, long nk,
 *           double alpha, double beta,
 *           double *C, const double *A, const double *B);
 *
 * Row-major double matrices:
 *   A: ni x nk,  B: nk x nj,  C: ni x nj  (C is read and written)
 *
 * System V AMD64: di=ni, si=nj, dx=nk, xmm0=alpha, xmm1=beta,
 *                 rcx=C, r8=A, r9=B.
 *
 * Equivalent C:
 *   for i: C[i][j] *= beta;  C[i][j] += alpha*A[i][k]*B[k][j]   (k asc.)
 */

        .text
        .globl  gemm
        .type   gemm, @function
gemm:
        pushq   %rbx                    /* callee-saved register */

        movq    %rsi, %rbx
        andq    $-4, %rbx               /* rbx = nj & ~3  (end of vector part) */

        /* ymm5 = {beta,beta,beta,beta} */
        vmovddup        %xmm1, %xmm5
        vinsertf128     $1, %xmm5, %ymm5, %ymm5

.Lrow:                                  /* rdi = number of rows of C left */
        /* ---------------- C[i][j] *= beta ---------------- */
        xorq    %rax, %rax
        jmp     .Lbeta_vec_test
.Lbeta_vec:
        vmovupd         (%rcx,%rax,8), %ymm3
        vmulpd          %ymm5, %ymm3, %ymm3
        vmovupd         %ymm3, (%rcx,%rax,8)
        addq    $4, %rax
.Lbeta_vec_test:
        cmpq    %rbx, %rax
        jl      .Lbeta_vec

        movq    %rbx, %rax              /* remainder columns */
        jmp     .Lbeta_sca_test
.Lbeta_sca:
        vmovsd          (%rcx,%rax,8), %xmm3
        vmulsd          %xmm1, %xmm3, %xmm3
        vmovsd          %xmm3, (%rcx,%rax,8)
        incq    %rax
.Lbeta_sca_test:
        cmpq    %rsi, %rax
        jl      .Lbeta_sca

        /* ---- C[i][j] += alpha * A[i][k] * B[k][j] ---- */
        xorq    %r11, %r11              /* r11 = k */
        movq    %r9, %r10               /* r10 = &B[k][0] */
        jmp     .Lk_test
.Lk:
        /* s = alpha * A[i][k], broadcast to 4 lanes */
        vmovsd          (%r8,%r11,8), %xmm2
        vmulsd          %xmm0, %xmm2, %xmm2
        vmovddup        %xmm2, %xmm2
        vinsertf128     $1, %xmm2, %ymm2, %ymm2

        xorq    %rax, %rax
        jmp     .Lj_vec_test
.Lj_vec:
        vmovupd         (%rcx,%rax,8), %ymm3   /* C[i][j..j+3] */
        vmovupd         (%r10,%rax,8), %ymm4   /* B[k][j..j+3] */
        vmulpd          %ymm2, %ymm4, %ymm4    /* s * B[k][..] */
        vaddpd          %ymm4, %ymm3, %ymm3
        vmovupd         %ymm3, (%rcx,%rax,8)
        addq    $4, %rax
.Lj_vec_test:
        cmpq    %rbx, %rax
        jl      .Lj_vec

        movq    %rbx, %rax              /* remainder columns */
        jmp     .Lj_sca_test
.Lj_sca:
        vmovsd          (%rcx,%rax,8), %xmm3
        vmovsd          (%r10,%rax,8), %xmm4
        vmulsd          %xmm2, %xmm4, %xmm4    /* lane 0 of xmm2 holds s */
        vaddsd          %xmm4, %xmm3, %xmm3
        vmovsd          %xmm3, (%rcx,%rax,8)
        incq    %rax
.Lj_sca_test:
        cmpq    %rsi, %rax
        jl      .Lj_sca

        leaq    (%r10,%rsi,8), %r10     /* r10 = &B[k+1][0] */
        incq    %r11
.Lk_test:
        cmpq    %rdx, %r11
        jl      .Lk

        /* next row of C and of A */
        leaq    (%rcx,%rsi,8), %rcx     /* C row += nj */
        leaq    (%r8,%rdx,8), %r8       /* A row += nk */
        decq    %rdi
        jnz     .Lrow

        vzeroupper
        popq    %rbx
        ret

        .size   gemm, .-gemm
