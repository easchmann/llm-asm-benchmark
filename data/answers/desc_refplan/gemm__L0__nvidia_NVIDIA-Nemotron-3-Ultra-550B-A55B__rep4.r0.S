.text
.globl gemm
.type gemm, @function
gemm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    /* rbx = nj & -4  (end of vector part over columns) */
    movq    %rsi, %rbx
    andq    $-4, %rbx

    /* r12 = 8*nj (row stride of C and B) */
    movq    %rsi, %r12
    shlq    $3, %r12

    /* r13 = 8*nk (row stride of A) */
    movq    %rdx, %r13
    shlq    $3, %r13

    /* ymm5 = broadcast(beta) */
    vbroadcastsd %xmm1, %ymm5

    /* Outer loop over rows i of C */
    /* rdi = remaining rows (ni) */
    /* rcx = current row of C */
    /* r8  = current row of A */
.Louter_row:
    /* ---- Scale row of C by beta ---- */
    /* Vector part: j = 0 .. rbx-1 step 4 */
    testq   %rbx, %rbx
    jz      .Lscalar_beta_start
    xorq    %rax, %rax
.Lvec_beta:
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .Lvec_beta

    /* Scalar part: j = rbx .. nj-1 */
.Lscalar_beta_start:
    movq    %rbx, %rax
.Lscalar_beta:
    cmpq    %rsi, %rax
    jge     .Lbeta_done
    vmovsd  (%rcx,%rax,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lscalar_beta

.Lbeta_done:
    /* ---- k-loop: C[i][j] += alpha * A[i][k] * B[k][j] ---- */
    /* r11 = k, r10 = pointer to row k of B */
    xorq    %r11, %r11
    movq    %r9, %r10
.Lk_loop:
    cmpq    %rdx, %r11
    jge     .Lk_done

    /* s = alpha * A[i][k] */
    vmovsd  (%r8,%r11,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    /* Vector part over j */
    testq   %rbx, %rbx
    jz      .Lscalar_k_start
    xorq    %rax, %rax
.Lvec_k:
    vmovupd (%r10,%rax,8), %ymm3          /* B[k][j..j+3] */
    vmulpd  %ymm2, %ymm3, %ymm3           /* s * B[k][j..j+3] */
    vmovupd (%rcx,%rax,8), %ymm4          /* C[i][j..j+3] */
    vaddpd  %ymm3, %ymm4, %ymm4           /* C += s*B */
    vmovupd %ymm4, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .Lvec_k

    /* Scalar part over j */
.Lscalar_k_start:
    movq    %rbx, %rax
.Lscalar_k:
    cmpq    %rsi, %rax
    jge     .Lscalar_k_done
    vmovsd  (%r10,%rax,8), %xmm3          /* B[k][j] */
    vmulsd  %xmm2, %xmm3, %xmm3           /* s * B[k][j] */
    vmovsd  (%rcx,%rax,8), %xmm4          /* C[i][j] */
    vaddsd  %xmm3, %xmm4, %xmm4           /* C += s*B */
    vmovsd  %xmm4, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lscalar_k

.Lscalar_k_done:
    /* Next k */
    incq    %r11
    addq    %r12, %r10                    /* advance to next row of B (8*nj) */
    jmp     .Lk_loop

.Lk_done:
    /* Advance to next row of C and A */
    addq    %r12, %rcx                    /* C row stride = 8*nj */
    addq    %r13, %r8                     /* A row stride = 8*nk */
    decq    %rdi
    jnz     .Louter_row

    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gemm, .-gemm
