.globl gemm
.type gemm, @function
gemm:
    pushq   %rbx                    # save callee-saved rbx

    # rbx = nj & -4 (end of vector part over columns)
    movq    %rsi, %rbx
    andq    $-4, %rbx

    # ymm5 = broadcast(beta) for vector scaling of C
    vbroadcastsd %xmm1, %ymm5

    # rdi = ni (row counter), rcx = C row pointer, r8 = A row pointer
    # rsi = nj, rdx = nk, r9 = B base pointer
    # xmm0 = alpha, xmm1 = beta (kept for scalar parts)

.row_loop:
    # --- Scale current row of C by beta ---
    # Vector part: j = 0 .. rbx-1 step 4
    xorq    %rax, %rax
    testq   %rbx, %rbx
    jz      .scale_scalar
.scale_vector:
    vmovupd (%rcx,%rax,8), %ymm3           # load C[i][j..j+3]
    vmulpd  %ymm5, %ymm3, %ymm3            # multiply by beta
    vmovupd %ymm3, (%rcx,%rax,8)           # store back
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .scale_vector

    # Scalar part: j = rbx .. nj-1
.scale_scalar:
    cmpq    %rsi, %rax
    jge     .scale_done
.scale_scalar_loop:
    vmovsd  (%rcx,%rax,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3            # beta * C[i][j]
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jl      .scale_scalar_loop

.scale_done:
    # --- Inner product over k ---
    xorq    %r11, %r11                     # k = 0
    movq    %r9, %r10                      # r10 = B + k * nj * 8 (starts at B)

.k_loop:
    cmpq    %rdx, %r11
    jge     .k_loop_done

    # Load A[i][k], compute alpha * A[i][k], broadcast to ymm2
    vmovsd  (%r8,%r11,8), %xmm2            # A[i][k]
    vmulsd  %xmm0, %xmm2, %xmm2            # alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2              # broadcast to 4 lanes

    # Vector part over j
    xorq    %rax, %rax
    testq   %rbx, %rbx
    jz      .k_scalar
.k_vector:
    vmovupd (%rcx,%rax,8), %ymm3           # C[i][j..j+3]
    vmovupd (%r10,%rax,8), %ymm4           # B[k][j..j+3]
    vmulpd  %ymm2, %ymm4, %ymm4            # (alpha*A[i][k]) * B[k][j..j+3]
    vaddpd  %ymm4, %ymm3, %ymm3            # accumulate
    vmovupd %ymm3, (%rcx,%rax,8)           # store back
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .k_vector

    # Scalar part over j
.k_scalar:
    cmpq    %rsi, %rax
    jge     .k_scalar_done
.k_scalar_loop:
    vmovsd  (%rcx,%rax,8), %xmm3           # C[i][j]
    vmovsd  (%r10,%rax,8), %xmm4           # B[k][j]
    vmulsd  %xmm2, %xmm4, %xmm4            # (alpha*A[i][k]) * B[k][j]
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jl      .k_scalar_loop

.k_scalar_done:
    # Advance to next row of B: r10 += nj * 8
    leaq    (%r10,%rsi,8), %r10
    incq    %r11
    jmp     .k_loop

.k_loop_done:
    # Advance to next row of C and A
    leaq    (%rcx,%rsi,8), %rcx            # C row += nj * 8
    leaq    (%r8,%rdx,8), %r8              # A row += nk * 8

    decq    %rdi                           # decrement row counter
    jnz     .row_loop

    popq    %rbx
    vzeroupper
    ret
.size gemm, .-gemm
