.text
.globl gemm
.type gemm, @function
gemm:
    pushq   %rbx                    # save callee-saved rbx

    movq    %rsi, %rbx              # rbx = nj
    andq    $-4, %rbx               # rbx = nj & -4  (end of vector part)

    vbroadcastsd %xmm1, %ymm5       # ymm5 = beta in all 4 lanes

    # rdi = ni (row counter), rcx = C row pointer, r8 = A row pointer
.Louter_loop:
    # ---- scale current row of C by beta ----
    xorq    %rax, %rax              # j = 0
    testq   %rbx, %rbx
    jz      .Lscalar_scale

.Lvector_scale:
    vmovupd (%rcx,%rax,8), %ymm3    # load 4 doubles
    vmulpd  %ymm5, %ymm3, %ymm3     # *= beta
    vmovupd %ymm3, (%rcx,%rax,8)    # store
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .Lvector_scale

.Lscalar_scale:
    cmpq    %rsi, %rax
    jge     .Lscale_done
.Lscalar_scale_loop:
    vmovsd  (%rcx,%rax,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3     # *= beta
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lscalar_scale_loop

.Lscale_done:
    # ---- inner loop over k (nk) ----
    xorq    %r11, %r11              # k = 0
    movq    %r9, %r10               # r10 = B (row 0)

.Lk_loop:
    # s = alpha * A[i][k]
    vmovsd  (%r8,%r11,8), %xmm2     # load A[i][k]
    vmulsd  %xmm0, %xmm2, %xmm2     # *= alpha
    vbroadcastsd %xmm2, %ymm2       # ymm2 = s in all lanes

    # update C row with B row k
    xorq    %rax, %rax              # j = 0
    testq   %rbx, %rbx
    jz      .Lscalar_k

.Lvector_k:
    vmovupd (%r10,%rax,8), %ymm3    # load B[k][j..j+3]
    vmulpd  %ymm2, %ymm3, %ymm3     # *= s
    vaddpd  (%rcx,%rax,8), %ymm3, %ymm3  # += C[i][j..j+3]
    vmovupd %ymm3, (%rcx,%rax,8)    # store
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .Lvector_k

.Lscalar_k:
    cmpq    %rsi, %rax
    jge     .Lk_done
.Lscalar_k_loop:
    vmovsd  (%r10,%rax,8), %xmm3    # load B[k][j]
    vmulsd  %xmm2, %xmm3, %xmm3     # *= s
    vaddsd  (%rcx,%rax,8), %xmm3, %xmm3  # += C[i][j]
    vmovsd  %xmm3, (%rcx,%rax,8)    # store
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lscalar_k_loop

.Lk_done:
    leaq    (%r10,%rsi,8), %r10     # r10 += 8*nj  (next row of B)
    incq    %r11
    cmpq    %rdx, %r11
    jl      .Lk_loop

    # advance to next row of C and A
    leaq    (%rcx,%rsi,8), %rcx     # rcx += 8*nj
    leaq    (%r8,%rdx,8), %r8       # r8  += 8*nk

    decq    %rdi                    # --ni
    jnz     .Louter_loop

    popq    %rbx
    vzeroupper
    ret
.size gemm, .-gemm
