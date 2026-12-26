/*
 * gemm:  C = alpha * A * B + beta * C        (all row-major, double)
 *
 * A : ni x nk,  B : nk x nj,  C : ni x nj.
 *
 * System V AMD64:
 *   rdi = ni, rsi = nj, rdx = nk, rcx = C, r8 = A, r9 = B
 *   xmm0 = alpha, xmm1 = beta
 *
 * Uses AVX/AVX2 (256-bit) only, no AVX-512, no function calls.
 */

        .text
        .p2align 4
        .globl  gemm
        .type   gemm, @function
gemm:
        pushq   %rbx
        vzeroupper

        /* rdi = ni (row counter)
         * rsi = nj (constant)
         * rdx = nk (constant)
         * rcx = &C[i][0],  r8 = &A[i][k]
         * r9  = &B[0][0],  r10 = &B[k][0]
         * rbx = nj & -4  (end of the SIMD part of a row)
         * rax = column index j,  r11 = k counter
         * ymm5 = beta broadcast,  ymm2 = alpha*A[i][k] broadcast
         */

        movq    %rsi, %rbx
        andq    $-4, %rbx               /* end of vector part of a row */
        vbroadcastsd %xmm1, %ymm5       /* ymm5 = beta */

.Lrow:                                  /* for i = 0 .. ni-1 */
        /* ---- C[i][:] *= beta ---- */
        xorl    %eax, %eax              /* j = 0 */
.Lscale_vec:
        cmpq    %rbx, %rax
        jge     .Lscale_scalar
        vmovups (%rcx,%rax,8), %ymm3
        vmulpd  %ymm5, %ymm3, %ymm3     /* C[i][j..j+3] *= beta */
        vmovups %ymm3, (%rcx,%rax,8)
        addq    $4, %rax
        jmp     .Lscale_vec

.Lscale_scalar:
        cmpq    %rsi, %rax
        jge     .Lscale_done
        vmovsd  (%rcx,%rax,8), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vmovsd  %xmm3, (%rcx,%rax,8)
        addq    $1, %rax
        jmp     .Lscale_scalar
.Lscale_done:

        /* ---- for k = 0 .. nk-1:  C[i][:] += (alpha*A[i][k]) * B[k][:] ---- */
        movq    %r9, %r10               /* r10 = &B[0][0] */
        movq    %rdx, %r11              /* r11 = nk */
.Lkloop:
        vmulsd  (%r8), %xmm0, %xmm2     /* xmm2 = alpha * A[i][k] */
        vbroadcastsd %xmm2, %ymm2       /* broadcast s over 4 lanes */
        addq    $8, %r8                 /* r8 -> &A[i][k+1]  (and &A[i+1][0] at end of row) */
        xorl    %eax, %eax              /* j = 0 */

.Lkvec:
        cmpq    %rbx, %rax
        jge     .Lkscalar
        vmovups (%r10,%rax,8), %ymm3    /* B[k][j..j+3] */
        vmovups (%rcx,%rax,8), %ymm4    /* C[i][j..j+3] */
        vmulpd  %ymm2, %ymm3, %ymm3     /* s * B[k][j..j+3] */
        vaddpd  %ymm4, %ymm3, %ymm4
        vmovups %ymm4, (%rcx,%rax,8)
        addq    $4, %rax
        jmp     .Lkvec

.Lkscalar:
        cmpq    %rsi, %rax
        jge     .Lkdone
        vmovsd  (%r10,%rax,8), %xmm3
        vmulsd  %xmm2, %xmm3, %xmm3     /* s * B[k][j] */
        vaddsd  (%rcx,%rax,8), %xmm3, %xmm4
        vmovsd  %xmm4, (%rcx,%rax,8)
        addq    $1, %rax
        jmp     .Lkscalar
.Lkdone:
        leaq    (%r10,%rsi,8), %r10     /* r10 -> &B[k+1][0] */
        subq    $1, %r11
        jnz     .Lkloop

        /* ---- next row of C (and, via r8, of A) ---- */
        leaq    (%rcx,%rsi,8), %rcx     /* rcx -> &C[i+1][0] */
        subq    $1, %rdi
        jnz     .Lrow

        vzeroupper
        popq    %rbx
        ret
        .size   gemm, .-gemm

        .section        .note.GNU-stack,"",@progbits
