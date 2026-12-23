/*
 * void gemm(long ni, long nj, long nk,
 *           double alpha, double beta,
 *           double *C, const double *A, const double *B);
 *
 * Windows-free, System V AMD64 ABI:
 *   ni -> rdi, nj -> rsi, nk -> rdx, alpha -> xmm0, beta -> xmm1,
 *   C -> rcx, A -> r8, B -> r9.
 *
 * C is ni x nj, A is ni x nk, B is nk x nj, all row-major.
 */

        .text
        .globl  gemm
        .type   gemm, @function
gemm:
        pushq   %rbx

        /* rbx = end of the vectorizable part of a row (nj & ~3) */
        movq    %rsi, %rbx
        andq    $-4, %rbx

        /* ymm5 = beta in all four lanes (xmm1 stays untouched) */
        vbroadcastsd %xmm1, %ymm5

        testq   %rdi, %rdi                 /* ni >= 1 by contract, but be safe */
        jz      .Ldone

        .p2align 4
.Lrow:
        /* ---------------------------------------------------------
         * step 1:  C[i][j] <- beta * C[i][j]   for all j
         * --------------------------------------------------------- */
        xorq    %rax, %rax                 /* j = 0 */
        testq   %rbx, %rbx
        jz      .Lscale_scalar

        .p2align 4
.Lscale_vec:
        vmovupd (%rcx,%rax,8), %ymm3
        vmulpd  %ymm5, %ymm3, %ymm3        /* ymm3 *= beta */
        vmovupd %ymm3, (%rcx,%rax,8)
        addq    $4, %rax
        cmpq    %rbx, %rax
        jb      .Lscale_vec

.Lscale_scalar:
        jmp     .Lscale_scalar_test
.Lscale_scalar_body:
        vmovsd  (%rcx,%rax,8), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vmovsd  %xmm3, (%rcx,%rax,8)
        incq    %rax
.Lscale_scalar_test:
        cmpq    %rsi, %rax
        jb      .Lscale_scalar_body

        /* ---------------------------------------------------------
         * step 2:  accumulate alpha * A[i][k] * B[k][*] over k
         * --------------------------------------------------------- */
        xorq    %r11, %r11                 /* k = 0 */
        movq    %r9, %r10                  /* r10 = row 0 of B */
        jmp     .Lk_test

        .p2align 4
.Lk:
        /* s = alpha * A[i][k] ; ymm2 = s in every lane */
        vmovsd  (%r8,%r11,8), %xmm6
        vmulsd  %xmm0, %xmm6, %xmm6
        vbroadcastsd %xmm6, %ymm2

        xorq    %rax, %rax                 /* j = 0 */
        testq   %rbx, %rbx
        jz      .Lacc_scalar

        .p2align 4
.Lacc_vec:
        vmovupd (%r10,%rax,8), %ymm3       /* B[k][j..j+3] */
        vmulpd  %ymm2, %ymm3, %ymm3        /* s * B[k][j..j+3] */
        vmovupd (%rcx,%rax,8), %ymm4       /* C[i][j..j+3] */
        vaddpd  %ymm3, %ymm4, %ymm4
        vmovupd %ymm4, (%rcx,%rax,8)
        addq    $4, %rax
        cmpq    %rbx, %rax
        jb      .Lacc_vec

.Lacc_scalar:
        jmp     .Lacc_scalar_test
.Lacc_scalar_body:
        vmovsd  (%r10,%rax,8), %xmm3       /* B[k][j] */
        vmulsd  %xmm6, %xmm3, %xmm3        /* s * B[k][j] */
        vaddsd  (%rcx,%rax,8), %xmm3, %xmm4
        vmovsd  %xmm4, (%rcx,%rax,8)
        incq    %rax
.Lacc_scalar_test:
        cmpq    %rsi, %rax
        jb      .Lacc_scalar_body

        leaq    (%r10,%rsi,8), %r10        /* next row of B */
        incq    %r11
.Lk_test:
        cmpq    %rdx, %r11
        jb      .Lk

        /* next row of C and of A */
        leaq    (%rcx,%rsi,8), %rcx
        leaq    (%r8,%rdx,8), %r8
        decq    %rdi
        jnz     .Lrow

.Ldone:
        vzeroupper
        popq    %rbx
        ret

        .size   gemm, .-gemm
        .section .note.GNU-stack,"",@progbits
