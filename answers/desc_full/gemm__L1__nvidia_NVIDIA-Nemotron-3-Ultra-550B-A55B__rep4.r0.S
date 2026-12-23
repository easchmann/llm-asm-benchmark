.section .text
.global gemm
.type gemm, @function
gemm:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ------------------------------------------------------------
    # Argument registers (System V AMD64 ABI):
    #   rdi = ni, rsi = nj, rdx = nk
    #   xmm0 = alpha, xmm1 = beta
    #   rcx = C, r8 = A, r9 = B
    # ------------------------------------------------------------
    movq    %rdi, %r12          # ni
    movq    %rsi, %r13          # nj
    movq    %rdx, %r14          # nk
    movq    %rcx, %rbx          # C (base)
    movq    %r8,  %rbp          # A (base)
    movq    %r9,  %r15          # B (base)

    # Broadcast alpha and beta to 256-bit vectors
    vbroadcastsd %xmm0, %ymm0   # ymm0 = alpha (4 copies)
    vbroadcastsd %xmm1, %ymm1   # ymm1 = beta  (4 copies)

    # Precompute row strides in bytes (8 bytes per double)
    movq    %r13, %r11
    shlq    $3, %r11            # r11 = nj * 8  (stride for C and B rows)
    movq    %r14, %r8
    shlq    $3, %r8             # r8  = nk * 8  (stride for A rows)

    # Row pointers for the current i
    movq    %rbx, %r10          # C_row = C
    movq    %rbp, %r9           # A_row = A

    # ============================================================
    # Step 1: Scale C by beta  (C <- beta * C)
    # ============================================================
    xorq    %rax, %rax          # i = 0
scale_i_loop:
    cmpq    %r12, %rax
    jge     scale_i_done

    # Vectorized loop over j (step 4)
    xorq    %rcx, %rcx          # j = 0
    movq    %r13, %rdx
    subq    $4, %rdx            # rdx = nj - 4
    jl      scale_scalar_tail   # nj < 4 -> scalar only

scale_vec_loop:
    cmpq    %rcx, %rdx
    jl      scale_vec_done

    vmovupd (%r10,%rcx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r10,%rcx,8)

    addq    $4, %rcx
    jmp     scale_vec_loop

scale_vec_done:
    cmpq    %r13, %rcx
    jge     scale_i_next

scale_scalar_tail:
    movsd   (%r10,%rcx,8), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, (%r10,%rcx,8)
    incq    %rcx
    cmpq    %r13, %rcx
    jl      scale_scalar_tail

scale_i_next:
    addq    %r11, %r10          # C_row += nj*8
    addq    %r8,  %r9           # A_row += nk*8
    incq    %rax
    jmp     scale_i_loop

scale_i_done:
    # Reset row pointers for the multiplication phase
    movq    %rbx, %r10          # C_row = C
    movq    %rbp, %r9           # A_row = A

    # ============================================================
    # Step 2: C += alpha * A * B
    # Loop order: i -> k -> j (inner loop vectorized over j)
    # ============================================================
    xorq    %rax, %rax          # i = 0
gemm_i_loop:
    cmpq    %r12, %rax
    jge     gemm_done

    movq    %r15, %rdx          # B_row = B (start of B for this i)
    xorq    %rcx, %rcx          # k = 0
gemm_k_loop:
    cmpq    %r14, %rcx
    jge     gemm_k_done

    # Load A[i][k] and scale by alpha
    movsd   (%r9,%rcx,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2       # xmm2 = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2         # ymm2 = broadcasted alpha*A[i][k]

    # Vectorized loop over j (step 4)
    xorq    %rsi, %rsi          # j = 0
    movq    %r13, %rdi
    subq    $4, %rdi            # rdi = nj - 4
    jl      gemm_scalar_tail    # nj < 4 -> scalar only

gemm_vec_loop:
    cmpq    %rsi, %rdi
    jl      gemm_vec_done

    vmovupd (%rdx,%rsi,8), %ymm3   # B[k][j:j+3]
    vmovupd (%r10,%rsi,8), %ymm4   # C[i][j:j+3]
    vmulpd  %ymm2, %ymm3, %ymm5    # ymm5 = alpha*A[i][k] * B[k][j:j+3]
    vaddpd  %ymm5, %ymm4, %ymm4    # ymm4 = C + alpha*A*B
    vmovupd %ymm4, (%r10,%rsi,8)   # store updated C

    addq    $4, %rsi
    jmp     gemm_vec_loop

gemm_vec_done:
    cmpq    %r13, %rsi
    jge     gemm_k_next

gemm_scalar_tail:
    movsd   (%rdx,%rsi,8), %xmm3   # B[k][j]
    mulsd   %xmm2, %xmm3           # alpha*A*B
    movsd   (%r10,%rsi,8), %xmm4   # C[i][j]
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%r10,%rsi,8)
    incq    %rsi
    cmpq    %r13, %rsi
    jl      gemm_scalar_tail

gemm_k_next:
    addq    %r11, %rdx          # B_row += nj*8
    incq    %rcx
    jmp     gemm_k_loop

gemm_k_done:
    addq    %r11, %r10          # C_row += nj*8
    addq    %r8,  %r9           # A_row += nk*8
    incq    %rax
    jmp     gemm_i_loop

gemm_done:
    vzeroupper                  # clean upper YMM state

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
