.globl mm3
.type mm3, @function
.text

mm3:
    push %rbp
    mov %rsp, %rbp
    sub $256, %rsp

    # Save arguments to local stack slots
    # After push %rbp + mov %rsp,%rbp:
    #   8(%rbp)  = return address
    #  16(%rbp)  = A  (7th arg)
    #  24(%rbp)  = B  (8th arg)
    #  32(%rbp)  = F  (9th arg)
    #  40(%rbp)  = C  (10th arg)
    #  48(%rbp)  = D  (11th arg)
    #  56(%rbp)  = G  (12th arg)
    mov %rdi, -8(%rbp)       # ni
    mov %rsi, -16(%rbp)      # nj
    mov %rdx, -24(%rbp)      # nk
    mov %rcx, -32(%rbp)      # nl
    mov %r8,  -40(%rbp)      # nm
    mov %r9,  -48(%rbp)      # E
    mov 16(%rbp), %rax       # A
    mov %rax, -56(%rbp)
    mov 24(%rbp), %rax       # B
    mov %rax, -64(%rbp)
    mov 32(%rbp), %rax       # F
    mov %rax, -72(%rbp)
    mov 40(%rbp), %rax       # C
    mov %rax, -80(%rbp)
    mov 48(%rbp), %rax       # D
    mov %rax, -88(%rbp)
    mov 56(%rbp), %rax       # G
    mov %rax, -96(%rbp)

    # ============================================================
    # First multiply: E = A * B
    # A is ni x nk, B is nk x nj, E is ni x nj
    # ============================================================
    xor %rax, %rax              # i = 0
.L1_outer:
    mov -8(%rbp), %rcx
    cmp %rax, %rcx
    jge .L1_done

    # A_row_start = A + i * nk * 8
    mov -56(%rbp), %rdx
    mov -24(%rbp), %rsi
    imul %rax, %rsi
    shl $3, %rsi
    add %rsi, %rdx

    # E_row_start = E + i * nj * 8
    mov -48(%rbp), %r10
    mov -16(%rbp), %r11
    imul %rax, %r11
    shl $3, %r11
    add %r11, %r10

    xor %rbx, %rbx              # j = 0
    mov -16(%rbp), %r11         # middle loop bound = nj
.L1_mid:
    cmp %rbx, %r11
    jge .L1_i_done

    # B_col_start = B + j * 8
    mov -64(%rbp), %rsi
    mov %rbx, %r12
    shl $3, %r12
    add %r12, %rsi

    # B_stride = nj * 8
    mov -16(%rbp), %r12
    shl $3, %r12

    # Inner loop: sum += A[i*nk+p] * B[p*nj+j]
    mov %rdx, %rcx              # A_ptr
    xorpd %xmm0, %xmm0         # accumulator = 0
    mov -24(%rbp), %r13        # p count = nk
.L1_inner:
    movsd (%rcx), %xmm1
    movsd (%rsi), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    add $8, %rcx
    add %r12, %rsi
    dec %r13
    jne .L1_inner

    # E[i*nj + j] = sum
    mov %rbx, %r13
    shl $3, %r13
    add %r13, %r10
    movsd %xmm0, (%r10)

    inc %rbx
    jmp .L1_mid
.L1_i_done:
    inc %rax
    jmp .L1_outer
.L1_done:

    # ============================================================
    # Second multiply: F = C * D
    # C is nj x nm, D is nm x nl, F is nj x nl
    # ============================================================
    xor %rax, %rax              # i = 0
.L2_outer:
    mov -16(%rbp), %rcx
    cmp %rax, %rcx
    jge .L2_done

    # C_row_start = C + i * nm * 8
    mov -80(%rbp), %rdx
    mov -40(%rbp), %rsi
    imul %rax, %rsi
    shl $3, %rsi
    add %rsi, %rdx

    # F_row_start = F + i * nl * 8
    mov -72(%rbp), %r10
    mov -32(%rbp), %r11
    imul %rax, %r11
    shl $3, %r11
    add %r11, %r10

    xor %rbx, %rbx              # j = 0
    mov -32(%rbp), %r11         # middle loop bound = nl
.L2_mid:
    cmp %rbx, %r11
    jge .L2_i_done

    # D_col_start = D + j * 8
    mov -88(%rbp), %rsi
    mov %rbx, %r12
    shl $3, %r12
    add %r12, %rsi

    # D_stride = nl * 8
    mov -32(%rbp), %r12
    shl $3, %r12

    # Inner loop: sum += C[i*nm+p] * D[p*nl+j]
    mov %rdx, %rcx              # C_ptr
    xorpd %xmm0, %xmm0
    mov -40(%rbp), %r13        # p count = nm
.L2_inner:
    movsd (%rcx), %xmm1
    movsd (%rsi), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    add $8, %rcx
    add %r12, %rsi
    dec %r13
    jne .L2_inner

    # F[i*nl + j] = sum
    mov %rbx, %r13
    shl $3, %r13
    add %r13, %r10
    movsd %xmm0, (%r10)

    inc %rbx
    jmp .L2_mid
.L2_i_done:
    inc %rax
    jmp .L2_outer
.L2_done:

    # ============================================================
    # Third multiply: G = E * F
    # E is ni x nj, F is nj x nl, G is ni x nl
    # ============================================================
    xor %rax, %rax              # i = 0
.L3_outer:
    mov -8(%rbp), %rcx
    cmp %rax, %rcx
    jge .L3_done

    # E_row_start = E + i * nj * 8
    mov -48(%rbp), %rdx
    mov -16(%rbp), %rsi
    imul %rax, %rsi
    shl $3, %rsi
    add %rsi, %rdx

    # G_row_start = G + i * nl * 8
    mov -96(%rbp), %r10
    mov -32(%rbp), %r11
    imul %rax, %r11
    shl $3, %r11
    add %r11, %r10

    xor %rbx, %rbx              # j = 0
    mov -32(%rbp), %r11         # middle loop bound = nl
.L3_mid:
    cmp %rbx, %r11
    jge .L3_i_done

    # F_col_start = F + j * 8
    mov -72(%rbp), %rsi
    mov %rbx, %r12
    shl $3, %r12
    add %r12, %rsi

    # F_stride = nl * 8
    mov -32(%rbp), %r12
    shl $3, %r12

    # Inner loop: sum += E[i*nj+p] * F[p*nl+j]
    mov %rdx, %rcx              # E_ptr
    xorpd %xmm0, %xmm0
    mov -16(%rbp), %r13        # p count = nj
.L3_inner:
    movsd (%rcx), %xmm1
    movsd (%rsi), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    add $8, %rcx
    add %r12, %rsi
    dec %r13
    jne .L3_inner

    # G[i*nl + j] = sum
    mov %rbx, %r13
    shl $3, %r13
    add %r13, %r10
    movsd %xmm0, (%r10)

    inc %rbx
    jmp .L3_mid
.L3_i_done:
    inc %rax
    jmp .L3_outer
.L3_done:

    leave
    ret

.size mm3, .-mm3
