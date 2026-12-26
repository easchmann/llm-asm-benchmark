.globl mm3
.type mm3, @function
mm3:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # [rsp+48] = A, [rsp+56] = B, [rsp+64] = F
    # [rsp+72] = C, [rsp+80] = D, [rsp+88] = G
    
    # First: compute E = A @ B (ni x nk) @ (nk x nj) => (ni x nj)
    mov 48(%rsp), %r10  # r10 = A
    mov 56(%rsp), %r11  # r11 = B
    
    xor %rax, %rax      # i = 0
L_e_i_loop:
    cmp %rdi, %rax
    jge L_e_i_done
    
    xor %rbx, %rbx      # j = 0
L_e_j_loop:
    cmp %rsi, %rbx
    jge L_e_j_done
    
    xorpd %xmm0, %xmm0  # E[i*nj+j] = 0.0
    
    xor %r12, %r12      # k = 0
L_e_k_loop:
    cmp %rdx, %r12
    jge L_e_k_done
    
    # Load A[i*nk + k]
    mov %rax, %r13
    imul %rdx, %r13
    add %r12, %r13
    movsd (%r10, %r13, 8), %xmm1
    
    # Load B[k*nj + j]
    mov %r12, %r13
    imul %rsi, %r13
    add %rbx, %r13
    movsd (%r11, %r13, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r12
    jmp L_e_k_loop
    
L_e_k_done:
    # Store E[i*nj + j]
    mov %rax, %r13
    imul %rsi, %r13
    add %rbx, %r13
    movsd %xmm0, (%r9, %r13, 8)
    
    inc %rbx
    jmp L_e_j_loop
    
L_e_j_done:
    inc %rax
    jmp L_e_i_loop
    
L_e_i_done:
    
    # Second: compute F = C @ D (nj x nm) @ (nm x nl) => (nj x nl)
    mov 72(%rsp), %r10  # r10 = C
    mov 80(%rsp), %r11  # r11 = D
    mov 64(%rsp), %r12  # r12 = F
    
    xor %rax, %rax      # i = 0
L_f_i_loop:
    cmp %rsi, %rax      # nj
    jge L_f_i_done
    
    xor %rbx, %rbx      # j = 0
L_f_j_loop:
    cmp %rcx, %rbx      # nl
    jge L_f_j_done
    
    xorpd %xmm0, %xmm0  # F[i*nl+j] = 0.0
    
    xor %r13, %r13      # k = 0
L_f_k_loop:
    cmp %r8, %r13       # nm
    jge L_f_k_done
    
    # Load C[i*nm + k]
    mov %rax, %r14
    imul %r8, %r14
    add %r13, %r14
    movsd (%r10, %r14, 8), %xmm1
    
    # Load D[k*nl + j]
    mov %r13, %r14
    imul %rcx, %r14
    add %rbx, %r14
    movsd (%r11, %r14, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r13
    jmp L_f_k_loop
    
L_f_k_done:
    # Store F[i*nl + j]
    mov %rax, %r14
    imul %rcx, %r14
    add %rbx, %r14
    movsd %xmm0, (%r12, %r14, 8)
    
    inc %rbx
    jmp L_f_j_loop
    
L_f_j_done:
    inc %rax
    jmp L_f_i_loop
    
L_f_i_done:
    
    # Third: compute G = E @ F (ni x nj) @ (nj x nl) => (ni x nl)
    mov 64(%rsp), %r10  # r10 = F
    mov 88(%rsp), %r11  # r11 = G
    
    xor %rax, %rax      # i = 0
L_g_i_loop:
    cmp %rdi, %rax      # ni
    jge L_g_i_done
    
    xor %rbx, %rbx      # j = 0
L_g_j_loop:
    cmp %rcx, %rbx      # nl
    jge L_g_j_done
    
    xorpd %xmm0, %xmm0  # G[i*nl+j] = 0.0
    
    xor %r12, %r12      # k = 0
L_g_k_loop:
    cmp %rsi, %r12      # nj
    jge L_g_k_done
    
    # Load E[i*nj + k]
    mov %rax, %r13
    imul %rsi, %r13
    add %r12, %r13
    movsd (%r9, %r13, 8), %xmm1
    
    # Load F[k*nl + j]
    mov %r12, %r13
    imul %rcx, %r13
    add %rbx, %r13
    movsd (%r10, %r13, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r12
    jmp L_g_k_loop
    
L_g_k_done:
    # Store G[i*nl + j]
    mov %rax, %r13
    imul %rcx, %r13
    add %rbx, %r13
    movsd %xmm0, (%r11, %r13, 8)
    
    inc %rbx
    jmp L_g_j_loop
    
L_g_j_done:
    inc %rax
    jmp L_g_i_loop
    
L_g_i_done:
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
