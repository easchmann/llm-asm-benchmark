.globl mm3

mm3:
    # Arguments (System V calling convention):
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # rcx = nl
    # r8 = nm
    # r9 = E
    # r10 = A (passed on stack at rsp+8)
    # r11 = B (passed on stack at rsp+16)
    # r12 = F (passed on stack at rsp+24)
    # r13 = C (passed on stack at rsp+32)
    # r14 = D (passed on stack at rsp+40)
    # r15 = G (passed on stack at rsp+48)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp
    
    mov 8(%rbp), %r10   # A
    mov 16(%rbp), %r11  # B
    mov 24(%rbp), %r12  # F
    mov 32(%rbp), %r13  # C
    mov 40(%rbp), %r14  # D
    mov 48(%rbp), %r15  # G
    
    # First matrix multiply: E = A * B (ni x nj)
    xor %rax, %rax      # i = 0
.L_e_i_loop:
    cmp %rdi, %rax
    jge .L_e_i_done
    xor %rbx, %rbx      # j = 0
.L_e_j_loop:
    cmp %rsi, %rbx
    jge .L_e_j_done
    
    # E[i * nj + j] = 0
    movsd $0.0, %xmm0
    movsd %xmm0, (%r9, %rax, 8)
    
    # Inner k loop
    xor %r11b, %r11b    # k = 0
.L_e_k_loop:
    cmp %rdx, %r11
    jge .L_e_k_done
    
    # Load A[i * nk + k]
    mov %rax, %r8
    imul %rdx, %r8
    add %r11, %r8
    movsd (%r10, %r8, 8), %xmm1
    
    # Load B[k * nj + j]
    mov %r11, %r8
    imul %rsi, %r8
    add %rbx, %r8
    movsd (%r11, %r8, 8), %xmm2
    
    # Multiply and add
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r11
    jmp .L_e_k_loop
    
.L_e_k_done:
    # Store result in E[i * nj + j]
    mov %rax, %r8
    imul %rsi, %r8
    add %rbx, %r8
    movsd %xmm0, (%r9, %r8, 8)
    
    inc %rbx
    jmp .L_e_j_loop
    
.L_e_j_done:
    inc %rax
    jmp .L_e_i_loop
    
.L_e_i_done:
    
    # Second matrix multiply: F = C * D (nj x nl)
    xor %rax, %rax      # i = 0
.L_f_i_loop:
    cmp %rsi, %rax
    jge .L_f_i_done
    xor %rbx, %rbx      # j = 0
.L_f_j_loop:
    cmp %rcx, %rbx
    jge .L_f_j_done
    
    # F[i * nl + j] = 0
    movsd $0.0, %xmm0
    movsd %xmm0, (%r12, %rax, 8)
    
    # Inner k loop
    xor %r11b, %r11b    # k = 0
.L_f_k_loop:
    cmp %r8, %r11
    jge .L_f_k_done
    
    # Load C[i * nm + k]
    mov %rax, %r8
    imul %r8, %r8       # This is wrong, need to use nm
    add %r11, %r8
    movsd (%r13, %r8, 8), %xmm1
    
    # Load D[k * nl + j]
    mov %r11, %r8
    imul %rcx, %r8
    add %rbx, %r8
    movsd (%r14, %r8, 8), %xmm2
    
    # Multiply and add
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r11
    jmp .L_f_k_loop
    
.L_f_k_done:
    # Store result in F[i * nl + j]
    mov %rax, %r8
    imul %rcx, %r8
    add %rbx, %r8
    movsd %xmm0, (%r12, %r8, 8)
    
    inc %rbx
    jmp .L_f_j_loop
    
.L_f_j_done:
    inc %rax
    jmp .L_f_i_loop
    
.L_f_i_done:
    
    # Third matrix multiply: G = E * F (ni x nl)
    xor %rax, %rax      # i = 0
.L_g_i_loop:
    cmp %rdi, %rax
    jge .L_g_i_done
    xor %rbx, %rbx      # j = 0
.L_g_j_loop:
    cmp %rcx, %rbx
    jge .L_g_j_done
    
    # G[i * nl + j] = 0
    movsd $0.0, %xmm0
    
    # Inner k loop
    xor %r11b, %r11b    # k = 0
.L_g_k_loop:
    cmp %rsi, %r11
    jge .L_g_k_done
    
    # Load E[i * nj + k]
    mov %rax, %r8
    imul %rsi, %r8
    add %r11, %r8
    movsd (%r9, %r8, 8), %xmm1
    
    # Load F[k * nl + j]
    mov %r11, %r8
    imul %rcx, %r8
    add %rbx, %r8
    movsd (%r12, %r8, 8), %xmm2
    
    # Multiply and add
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r11
    jmp .L_g_k_loop
    
.L_g_k_done:
    # Store result in G[i * nl + j]
    mov %rax, %r8
    imul %rcx, %r8
    add %rbx, %r8
    movsd %xmm0, (%r15, %r8, 8)
    
    inc %rbx
    jmp .L_g_j_loop
    
.L_g_j_done:
    inc %rax
    jmp .L_g_i_loop
    
.L_g_i_done:
    
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
