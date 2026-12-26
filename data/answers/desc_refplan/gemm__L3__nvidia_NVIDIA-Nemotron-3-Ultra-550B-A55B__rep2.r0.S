.text
.globl gemm
.type gemm, @function
gemm:
    pushq   %rbx                    // rbx is callee-saved

    // rbx = nj & -4 (end of vector part over columns)
    movq    %rsi, %rbx
    andq    $-4, %rbx

    // Broadcast beta to ymm5 (four lanes)
    vbroadcastsd %xmm1, %ymm5

    // rdi = ni (row counter), rsi = nj, rdx = nk
    // rcx = C row pointer, r8 = A row pointer, r9 = B base pointer
    // xmm0 = alpha, xmm1 = beta (kept for scalar parts)

.Lrow_loop:
    // Scale current row of C by beta
    xorq    %rax, %rax              // j = 0

    // Vector part: j < rbx, step 4
    cmpq    $0, %rbx
    jle     .Lscalar_beta
.Lvec_beta_loop:
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .Lvec_beta_loop

    // Scalar part: rbx <= j < nj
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
    // k-loop: r11 = k index (0..nk-1), r10 = pointer to row k of B
    xorq    %r11, %r11
    movq    %r9, %r10

.Lk_loop:
    // s = alpha * A[i][k] (scalar in xmm2, then broadcast to ymm2)
    vmovsd  (%r8,%r11,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    // Vector part over columns
    xorq    %rax, %rax
    cmpq    $0, %rbx
    jle     .Lscalar_k
.Lvec_k_loop:
    vmovupd (%r10,%rax,8), %ymm3          // B[k][j..j+3]
    vmulpd  %ymm2, %ymm3, %ymm3           // s * B[k][j..j+3]
    vmovupd (%rcx,%rax,8), %ymm4          // C[i][j..j+3]
    vaddpd  %ymm3, %ymm4, %ymm4           // C[i][j..j+3] += s * B[k][j..j+3]
    vmovupd %ymm4, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .Lvec_k_loop

    // Scalar part over remaining columns
.Lscalar_k:
    cmpq    %rsi, %rax
    jge     .Lk_done
.Lscalar_k_loop:
    vmovsd  (%r10,%rax,8), %xmm3          // B[k][j]
    vmulsd  %xmm2, %xmm3, %xmm3           // s * B[k][j]
    vmovsd  (%rcx,%rax,8), %xmm4          // C[i][j]
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lscalar_k_loop

.Lk_done:
    // Advance to next row of B: r10 += 8 * nj
    leaq    (%r10,%rsi,8), %r10
    incq    %r11
    cmpq    %rdx, %r11
    jl      .Lk_loop

    // Advance to next row of C and A
    leaq    (%rcx,%rsi,8), %rcx           // C row stride = 8 * nj
    leaq    (%r8,%rdx,8), %r8             // A row stride = 8 * nk
    decq    %rdi
    jnz     .Lrow_loop

    popq    %rbx
    vzeroupper
    ret

.size gemm, .-gemm
