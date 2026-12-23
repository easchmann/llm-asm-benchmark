/*
 * gemm: C = alpha * A * B + beta * C
 *
 * A: ni x nk, row-major
 * B: nk x nj, row-major
 * C: ni x nj, row-major
 *
 * System V ABI:
 *   rdi = ni, rsi = nj, rdx = nk
 *   rcx = C, r8 = A, r9 = B
 *   xmm0 = alpha, xmm1 = beta
 */

    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq   %rbx
    movq    %rdi, %r12        /* r12 = ni */
    movq    %rsi, %r13        /* r13 = nj */
    movq    %rdx, %r14        /* r14 = nk */
    /* rcx = C, r8 = A, r9 = B */

    /* Compute rbx = nj & ~3 (vector columns) */
    movq    %r13, %rbx
    andq    $-4, %rbx

    /* Broadcast beta to ymm5 */
    movsd   %xmm1, %xmm5
    movhlps %xmm5, %xmm6      /* replicate */
    movdqa  %xmm5, %xmm5
    shufps  $0x44, %xmm6, %xmm6
    /* Actually, simpler: use broadcast from memory or vpshufd.
       Let's use: load beta into xmm5, then broadcast */
    /* xmm1 = beta, so: */
    movd    %xmm1, %xmm5
    vpshufd $0x00, %xmm5, %ymm5
    /* ymm5 = [beta, beta, beta, beta] */

row_loop:
    /* For row i: first scale C row by beta */
    movq    %r13, %r15        /* j counter for beta scaling */
    leaq    (%rcx, %r13, 1), %rax  /* not used directly */

    /* Vector part: j < rbx, step 4 */
    movq    %rbx, %r15        /* j vector count */
    testq   %r15, %r15
    je      .Lbeta_scalar
.Lbeta_vec:
    vmulps  %ymm5, (%rcx), %ymm0
    vstoreu %ymm0, (%rcx)
    addq    $4, %rcx
    subq    $4, %r15
    jne     .Lbeta_vec
.Lbeta_scalar:
    /* Scalar part: j from rbx to nj-1 */
    movq    %r13, %r15        /* nj */
    movq    %rbx, %rax        /* start at rbx */
    cmpq    %r15, %rax
    jge     .Lscale_done
.Lbeta_scalar_loop:
    mulsd   %xmm1, (%rcx, %rax, 8)
    addq    $1, %rax
    cmpq    %r15, %rax
    jl      .Lbeta_scalar_loop
.Lscale_done:
    /* Now C row has been scaled by beta. Add alpha * A*B row. */

    /* k loop */
    movq    %r14, %r11        /* k = 0, count = nk */
    movq    $0, %r11
    testq   %r14, %r14
    je      .Lrow_advance
.Lk_loop:
    /* s = alpha * A[i][k] */
    mulsd   %xmm0, (%r8, %r11, 8)
    /* Broadcast s to ymm2 */
    movd    %xmm0, %xmm2
    vpshufd $0x00, %xmm2, %ymm2

    /* Vector part over columns j < rbx */
    leaq    (%r9, %r13, 1), %rax  /* row stride of B = 8*nj, but we use r9 + k*8*nj */
    /* r9 points to B[k][0] */
    movq    %rbx, %rax        /* j vector counter */
    movq    %r13, %r15        /* nj for scalar */
    testq   %rbx, %rbx
    je      .Lk_scalar
.Lk_vec:
    vmulpd  %ymm2, (%r9, %rax, 8), %ymm3
    vaddpd  %ymm3, (%rcx, %rax, 8), %ymm3
    vstoreu %ymm3, (%rcx, %rax, 8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .Lk_vec
.Lk_scalar:
    /* Scalar part: j from rbx to nj-1 */
    movq    %rbx, %rax
    cmpq    %r15, %rax
    jge     .Lk_advance
.Lk_scalar_loop:
    mulsd   %xmm0, (%r8, %r11, 8)
    mulsd   (%r9, %rax, 8), %xmm0
    addsd   %xmm0, (%rcx, %rax, 8)
    addq    $1, %rax
    cmpq    %r15, %rax
    jl      .Lk_scalar_loop
.Lk_advance:
    /* Advance: r8 += 8 (next k in A row), r9 += 8*nj (next k in B) */
    addq    $8, %r8
    leaq    (%r9, %r13, 8), %r9
    addq    $1, %r11
    cmpq    %r14, %r11
    jl      .Lk_loop
.Lrow_advance:
    /* Advance to next row */
    leaq    (%rcx, %r13, 8), %rcx
    leaq    (%r8, %r14, 8), %r8
    decq    %r12
    jne     row_loop

    vzeroupper
    popq    %rbx
    ret

    .size gemm, .-gemm
