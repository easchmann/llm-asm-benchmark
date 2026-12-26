.globl mm2
.type mm2, @function
mm2:
    # Prologue: save callee-saved registers
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save xmm6, xmm7 (callee-saved) to stack
    sub     $32, %rsp
    vmovupd %xmm6, (%rsp)
    vmovupd %xmm7, 16(%rsp)

    # Load arguments from registers and stack
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A
    # Stack: 16(%rbp) = B, 24(%rbp) = C, 32(%rbp) = D
    mov     16(%rbp), %r10        # B
    mov     24(%rbp), %r11        # C
    mov     32(%rbp), %r12        # D

    # Save alpha and beta in callee-saved xmm registers
    vmovapd %xmm0, %xmm6          # alpha
    vmovapd %xmm1, %xmm7          # beta

    # ============================================================
    # First multiplication: tmp = alpha * A * B
    # tmp (ni x nj) = alpha * A (ni x nk) * B (nk x nj)
    # ============================================================
    xor     %r13, %r13            # i = 0
.L_i1:
    cmp     %r13, %rdi            # i < ni?
    jge     .L_done_i1

    # tmp_row = tmp + i * nj * 8
    mov     %r13, %rax
    imul    %rsi, %rax            # i * nj
    lea     (%r8,%rax,8), %rbx    # rbx = tmp_row

    # Zero tmp_row (vectorized)
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %r15, %r15            # j = 0
.L_zero_tmp_vec:
    cmp     %r15, %rsi
    jge     .L_zero_tmp_rem
    lea     4(%r15), %rax
    cmp     %rax, %rsi
    jl      .L_zero_tmp_vec_store
    jmp     .L_zero_tmp_rem
.L_zero_tmp_vec_store:
    vmovupd %ymm0, (%rbx,%r15,8)
    add     $4, %r15
    jmp     .L_zero_tmp_vec
.L_zero_tmp_rem:
    cmp     %r15, %rsi
    jge     .L_zero_tmp_done
    movq    $0, (%rbx,%r15,8)
    inc     %r15
    jmp     .L_zero_tmp_rem
.L_zero_tmp_done:

    # Inner loop over k
    xor     %r14, %r14            # k = 0
.L_k1:
    cmp     %r14, %rdx            # k < nk?
    jge     .L_done_k1

    # Load A[i][k] and broadcast
    mov     %r13, %rax
    imul    %rdx, %rax            # i * nk
    add     %r14, %rax            # + k
    vmovsd  (%r9,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # B_row = B + k * nj * 8
    mov     %r14, %rax
    imul    %rsi, %rax            # k * nj
    lea     (%r10,%rax,8), %rbp   # rbp = B_row

    # Accumulate into tmp_row
    xor     %r15, %r15            # j = 0
.L_j1_vec:
    cmp     %r15, %rsi
    jge     .L_j1_rem
    lea     4(%r15), %rax
    cmp     %rax, %rsi
    jl      .L_j1_vec_body
    jmp     .L_j1_rem
.L_j1_vec_body:
    vmovupd (%rbx,%r15,8), %ymm2  # load tmp[i][j:j+4]
    vmovupd (%rbp,%r15,8), %ymm3  # load B[k][j:j+4]
    vmulpd  %ymm1, %ymm3, %ymm3   # A[i][k] * B[k][j:j+4]
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rbx,%r15,8)  # store back
    add     $4, %r15
    jmp     .L_j1_vec
.L_j1_rem:
    cmp     %r15, %rsi
    jge     .L_done_j1
    vmovsd  (%rbx,%r15,8), %xmm2
    vmovsd  (%rbp,%r15,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rbx,%r15,8)
    inc     %r15
    jmp     .L_j1_rem
.L_done_j1:

    inc     %r14
    jmp     .L_k1
.L_done_k1:

    # Scale tmp_row by alpha
    vbroadcastsd %xmm6, %ymm6
    xor     %r15, %r15
.L_scale_tmp_vec:
    cmp     %r15, %rsi
    jge     .L_scale_tmp_rem
    lea     4(%r15), %rax
    cmp     %rax, %rsi
    jl      .L_scale_tmp_vec_body
    jmp     .L_scale_tmp_rem
.L_scale_tmp_vec_body:
    vmovupd (%rbx,%r15,8), %ymm2
    vmulpd  %ymm6, %ymm2, %ymm2
    vmovupd %ymm2, (%rbx,%r15,8)
    add     $4, %r15
    jmp     .L_scale_tmp_vec
.L_scale_tmp_rem:
    cmp     %r15, %rsi
    jge     .L_scale_tmp_done
    vmovsd  (%rbx,%r15,8), %xmm2
    vmulsd  %xmm6, %xmm2, %xmm2
    vmovsd  %xmm2, (%rbx,%r15,8)
    inc     %r15
    jmp     .L_scale_tmp_rem
.L_scale_tmp_done:

    inc     %r13
    jmp     .L_i1
.L_done_i1:

    # ============================================================
    # Second multiplication: D = beta * D + tmp * C
    # D (ni x nl) = beta * D + tmp (ni x nj) * C (nj x nl)
    # ============================================================
    xor     %r13, %r13            # i = 0
.L_i2:
    cmp     %r13, %rdi            # i < ni?
    jge     .L_done_i2

    # D_row = D + i * nl * 8
    mov     %r13, %rax
    imul    %rcx, %rax            # i * nl
    lea     (%r12,%rax,8), %rbx   # rbx = D_row

    # tmp_row = tmp + i * nj * 8
    mov     %r13, %rax
    imul    %rsi, %rax            # i * nj
    lea     (%r8,%rax,8), %r10    # r10 = tmp_row (reuse r10, B no longer needed)

    # Scale D_row by beta
    vbroadcastsd %xmm7, %ymm7
    xor     %r15, %r15            # j = 0
.L_scale_d_vec:
    cmp     %r15, %rcx
    jge     .L_scale_d_rem
    lea     4(%r15), %rax
    cmp     %rax, %rcx
    jl      .L_scale_d_vec_body
    jmp     .L_scale_d_rem
.L_scale_d_vec_body:
    vmovupd (%rbx,%r15,8), %ymm2
    vmulpd  %ymm7, %ymm2, %ymm2
    vmovupd %ymm2, (%rbx,%r15,8)
    add     $4, %r15
    jmp     .L_scale_d_vec
.L_scale_d_rem:
    cmp     %r15, %rcx
    jge     .L_scale_d_done
    vmovsd  (%rbx,%r15,8), %xmm2
    vmulsd  %xmm7, %xmm2, %xmm2
    vmovsd  %xmm2, (%rbx,%r15,8)
    inc     %r15
    jmp     .L_scale_d_rem
.L_scale_d_done:

    # Inner loop over k (columns of tmp / rows of C)
    xor     %r14, %r14            # k = 0
.L_k2:
    cmp     %r14, %rsi            # k < nj?
    jge     .L_done_k2

    # Load tmp[i][k] and broadcast
    vmovsd  (%r10,%r14,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # C_row = C + k * nl * 8
    mov     %r14, %rax
    imul    %rcx, %rax            # k * nl
    lea     (%r11,%rax,8), %rbp   # rbp = C_row

    # Accumulate into D_row
    xor     %r15, %r15            # j = 0
.L_j2_vec:
    cmp     %r15, %rcx
    jge     .L_j2_rem
    lea     4(%r15), %rax
    cmp     %rax, %rcx
    jl      .L_j2_vec_body
    jmp     .L_j2_rem
.L_j2_vec_body:
    vmovupd (%rbx,%r15,8), %ymm2  # load D[i][j:j+4]
    vmovupd (%rbp,%r15,8), %ymm3  # load C[k][j:j+4]
    vmulpd  %ymm1, %ymm3, %ymm3   # tmp[i][k] * C[k][j:j+4]
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rbx,%r15,8)  # store back
    add     $4, %r15
    jmp     .L_j2_vec
.L_j2_rem:
    cmp     %r15, %rcx
    jge     .L_done_j2
    vmovsd  (%rbx,%r15,8), %xmm2
    vmovsd  (%rbp,%r15,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rbx,%r15,8)
    inc     %r15
    jmp     .L_j2_rem
.L_done_j2:

    inc     %r14
    jmp     .L_k2
.L_done_k2:

    inc     %r13
    jmp     .L_i2
.L_done_i2:

    # Restore xmm6, xmm7
    vmovupd (%rsp), %xmm6
    vmovupd 16(%rsp), %xmm7
    add     $32, %rsp

    # Epilogue: restore callee-saved registers
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size mm2, .-mm2
