/* 
 * gemm: C = alpha * A * B + beta * C
 * A: ni x nk, B: nk x nj, C: ni x nj (row-major)
 * System V AMD64 ABI:
 *   rdi = ni, rsi = nj, rdx = nk
 *   rcx = C, r8 = A, r9 = B
 *   xmm0 = alpha, xmm1 = beta
 */

.section .text
.global gemm
.type gemm, @function
gemm:
    /* Save callee-saved register */
    pushq   %rbx

    /* rbx = nj & -4 (end of vectorized column loop) */
    movq    %rsi, %rbx
    andq    $-4, %rbx

    /* Broadcast beta to ymm5 for vector scaling */
    vbroadcastsd %xmm1, %ymm5

    /* Test if ni == 0 */
    testq   %rdi, %rdi
    jz      .Lend

.Lrow_loop:
    /* ---- Scale current row of C by beta ---- */
    /* Vector part: j = 0 .. rbx-1 step 4 */
    xorq    %rax, %rax
    cmpq    $0, %rbx
    je      .Lscalar_beta

.Lvec_beta:
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .Lvec_beta

    /* Scalar part: j = rbx .. nj-1 */
.Lscalar_beta:
    cmpq    %rsi, %rax
    jge     .Lbeta_done

.Lscalar_beta_loop:
    vmovsd  (%rcx,%rax,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lscalar_beta_loop

.Lbeta_done:
    /* ---- Rank-1 updates over k ---- */
    xorq    %r11, %r11          /* k = 0 */
    movq    %r9, %r10           /* r10 = current row of B */
    testq   %rdx, %rdx
    jz      .Lk_done

.Lk_loop:
    /* s = alpha * A[i][k] */
    vmovsd  (%r8,%r11,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2   /* broadcast s to ymm2 */

    /* Vector part over j */
    xorq    %rax, %rax
    cmpq    $0, %rbx
    je      .Lscalar_k

.Lvec_k:
    vmovupd (%rcx,%rax,8), %ymm3        /* load C */
    vmovupd (%r10,%rax,8), %ymm4        /* load B */
    vmulpd  %ymm2, %ymm4, %ymm4         /* B * s */
    vaddpd  %ymm4, %ymm3, %ymm3         /* C + s*B */
    vmovupd %ymm3, (%rcx,%rax,8)        /* store C */
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .Lvec_k

    /* Scalar part over j */
.Lscalar_k:
    cmpq    %rsi, %rax
    jge     .Lk_done_iter

.Lscalar_k_loop:
    vmovsd  (%rcx,%rax,8), %xmm3        /* load C */
    vmovsd  (%r10,%rax,8), %xmm4        /* load B */
    vmulsd  %xmm2, %xmm4, %xmm4         /* B * s (xmm2 holds scalar s) */
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)        /* store C */
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lscalar_k_loop

.Lk_done_iter:
    /* Advance to next row of B: r10 += 8 * nj */
    leaq    (%r10,%rsi,8), %r10
    incq    %r11
    cmpq    %rdx, %r11
    jl      .Lk_loop

.Lk_done:
    /* Advance to next row of C and A */
    leaq    (%rcx,%rsi,8), %rcx         /* C += 8 * nj */
    leaq    (%r8,%rdx,8), %r8           /* A += 8 * nk */
    decq    %rdi
    jnz     .Lrow_loop

.Lend:
    popq    %rbx
    vzeroupper
    ret

.size gemm, .-gemm
