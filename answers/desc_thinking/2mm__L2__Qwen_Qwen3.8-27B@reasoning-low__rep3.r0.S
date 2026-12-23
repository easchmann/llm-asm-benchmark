.text
.globl mm2
.type mm2, @function

mm2:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r10
    push %r11
    mov %rsp, %rbp
    sub $32, %rsp

    # Load B, C, D from stack (8 pushes = 64 bytes from entry)
    mov 72(%rbp), %r12      # B
    mov 80(%rbp), %r13      # C
    mov 88(%rbp), %r14      # D

    # %rdi=ni, %rsi=nj, %rdx=nk, %rcx=nl, %r8=tmp, %r9=A

    # Broadcast alpha and beta
    vbroadcastsd %xmm0, %ymm0
    vbroadcastsd %xmm1, %ymm1

    # Store byte strides on stack
    mov %rsi, %rax
    shl $3, %rax
    mov %rax, -8(%rbp)       # nj*8
    mov %rcx, %rax
    shl $3, %rax
    mov %rax, -16(%rbp)      # nl*8
    mov %rdx, %rax
    shl $3, %rax
    mov %rax, -24(%rbp)      # nk*8

    # ========== STEP 1: tmp = alpha * (A * B) ==========
    # tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # Vectorized over j (4 at a time)

    xor %rbx, %rbx           # i = 0
.L1_i:
    cmp %rdi, %rbx
    jge .L1_done

    xor %r15, %r15           # j = 0
.L1_j:
    lea 4(%r15), %rax
    cmp %rsi, %rax
    jge .L1_j_scalar_check

    # --- Vector: 4 j values ---
    vpxor %ymm2, %ymm2, %ymm2

    # A row pointer
    mov -24(%rbp), %r10
    imul %rbx, %r10
    lea (%r9, %r10), %r10    # r10 = A + i*nk*8
    mov -24(%rbp), %r11
    add %r10, %r11           # r11 = A row end

    # B column pointer (starts at B[0][j], advances by nj*8)
    mov %r15, %rax
    shl $3, %rax
    lea (%r12, %rax), %rax

.L1_k_vec:
    cmp %r11, %r10
    jge .L1_k_vec_done
    movsd (%r10), %xmm6
    vmovupd (%rax), %ymm3
    vbroadcastsd %xmm6, %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2
    add $8, %r10
    add -8(%rbp), %rax
    jmp .L1_k_vec
.L1_k_vec_done:

    # tmp[i][j..j+3] = alpha * vacc
    vmulpd %ymm0, %ymm2, %ymm2
    mov -8(%rbp), %r10
    imul %rbx, %r10
    mov %r15, %r11
    shl $3, %r11
    lea (%r8, %r10, 1), %r10
    add %r11, %r10
    vmovupd %ymm2, (%r10)

    add $4, %r15
    jmp .L1_j

.L1_j_scalar_check:
    cmp %rsi, %r15
    jge .L1_i_done

    # --- Scalar: 1 j value ---
    vpxor %xmm2, %xmm2, %xmm2

    mov -24(%rbp), %r10
    imul %rbx, %r10
    lea (%r9, %r10), %r10
    mov -24(%rbp), %r11
    add %r10, %r11

    mov %r15, %rax
    shl $3, %rax
    lea (%r12, %rax), %rax

.L1_k_s:
    cmp %r11, %r10
    jge .L1_k_s_done
    movsd (%r10), %xmm6
    movsd (%rax), %xmm3
    vmulsd %xmm6, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    add $8, %r10
    add -8(%rbp), %rax
    jmp .L1_k_s
.L1_k_s_done:

    vmulsd %xmm0, %xmm2, %xmm2
    mov -8(%rbp), %r10
    imul %rbx, %r10
    mov %r15, %r11
    shl $3, %r11
    lea (%r8, %r10, 1), %r10
    add %r11, %r10
    movsd %xmm2, (%r10)

    add $1, %r15
    jmp .L1_j_scalar_check

.L1_i_done:
    add $1, %rbx
    jmp .L1_i
.L1_done:

    # ========== STEP 2: D = tmp * C + beta * D ==========
    # D[i][l] = sum_j tmp[i][j] * C[j][l] + beta * D[i][l]
    # Vectorized over l (4 at a time)

    xor %rbx, %rbx           # i = 0
.L2_i:
    cmp %rdi, %rbx
    jge .L2_done

    xor %r15, %r15           # l = 0
.L2_l:
    lea 4(%r15), %rax
    cmp %rcx, %rax
    jge .L2_l_scalar_check

    # --- Vector: 4 l values ---
    vpxor %ymm2, %ymm2, %ymm2

    # tmp row pointer
    mov -8(%rbp), %r10
    imul %rbx, %r10
    lea (%r8, %r10), %r10    # r10 = tmp + i*nj*8
    mov -8(%rbp), %r11
    add %r10, %r11           # r11 = tmp row end

    # C column pointer (starts at C[0][l], advances by nl*8)
    mov %r15, %rax
    shl $3, %rax
    lea (%r13, %rax), %rax

.L2_k_vec:
    cmp %r11, %r10
    jge .L2_k_vec_done
    movsd (%r10), %xmm6
    vmovupd (%rax), %ymm3
    vbroadcastsd %xmm6, %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2
    add $8, %r10
    add -16(%rbp), %rax
    jmp .L2_k_vec
.L2_k_vec_done:

    # D[i][l..l+3] = vacc + beta * D[i][l..l+3]
    mov -16(%rbp), %r10
    imul %rbx, %r10
    mov %r15, %r11
    shl $3, %r11
    lea (%r14, %r10, 1), %r10
    add %r11, %r10

    vmovupd (%r10), %ymm5
    vmulpd %ymm1, %ymm5, %ymm5
    vaddpd %ymm2, %ymm5, %ymm5
    vmovupd %ymm5, (%r10)

    add $4, %r15
    jmp .L2_l

.L2_l_scalar_check:
    cmp %rcx, %r15
    jge .L2_i_done

    # --- Scalar: 1 l value ---
    vpxor %xmm2, %xmm2, %xmm2

    mov -8(%rbp), %r10
    imul %rbx, %r10
    lea (%r8, %r10), %r10
    mov -8(%rbp), %r11
    add %r10, %r11

    mov %r15, %rax
    shl $3, %rax
    lea (%r13, %rax), %rax

.L2_k_s:
    cmp %r11, %r10
    jge .L2_k_s_done
    movsd (%r10), %xmm6
    movsd (%rax), %xmm3
    vmulsd %xmm6, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    add $8, %r10
    add -16(%rbp), %rax
    jmp .L2_k_s
.L2_k_s_done:

    # D[i][l] = sum + beta * D[i][l]
    mov -16(%rbp), %r10
    imul %rbx, %r10
    mov %r15, %r11
    shl $3, %r11
    lea (%r14, %r10, 1), %r10
    add %r11, %r10

    movsd (%r10), %xmm5
    vmulsd %xmm1, %xmm5, %xmm5
    vaddsd %xmm2, %xmm5, %xmm5
    movsd %xmm5, (%r10)

    add $1, %r15
    jmp .L2_l_scalar_check

.L2_i_done:
    add $1, %rbx
    jmp .L2_i
.L2_done:

    # Epilogue
    mov %rbp, %rsp
    pop %rbp
    pop %rbx
    pop %r12
    pop %r13
    pop %r14
    pop %r15
    pop %r10
    pop %r11
    ret

.size mm2, .-mm2
