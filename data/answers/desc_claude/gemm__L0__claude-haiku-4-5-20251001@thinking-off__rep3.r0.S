.globl gemm

gemm:
    # Arguments (System V AMD64 ABI):
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # xmm0 = alpha
    # xmm1 = beta
    # rcx = C
    # r8 = A
    # r9 = B
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Save non-volatile XMM registers
    sub rsp, 32
    movdqa xmm6, [rsp]  # Reserve space
    
    # Register allocation:
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # xmm0 = alpha
    # xmm1 = beta
    # rcx = C
    # r8 = A
    # r9 = B
    # r12 = current i
    # r13 = current j
    # r14 = current k
    # r15 = temp
    
    xor r12, r12        # i = 0
    
    # Main loop over i
.L_i_loop:
    cmp r12, rdi
    jge .L_i_end
    
    # Beta multiplication phase: multiply C[i * nj + j] by beta for all j
    xor r13, r13        # j = 0
    
.L_beta_loop:
    cmp r13, rsi
    jge .L_beta_end
    
    # Calculate index: i * nj + j
    mov rax, r12
    imul rax, rsi
    add rax, r13
    
    # C[i * nj + j] *= beta
    movsd xmm2, [rcx + rax * 8]
    mulsd xmm2, xmm1
    movsd [rcx + rax * 8], xmm2
    
    inc r13
    jmp .L_beta_loop
    
.L_beta_end:
    
    # K loop: accumulate products
    xor r14, r14        # k = 0
    
.L_k_loop:
    cmp r14, rdx
    jge .L_k_end
    
    # Load A[i * nk + k]
    mov rax, r12
    imul rax, rdx
    add rax, r14
    movsd xmm2, [r8 + rax * 8]
    
    # Multiply by alpha
    mulsd xmm2, xmm0    # xmm2 = alpha * A[i * nk + k]
    
    # J loop
    xor r13, r13        # j = 0
    
.L_j_loop:
    cmp r13, rsi
    jge .L_j_end
    
    # Load B[k * nj + j]
    mov rax, r14
    imul rax, rsi
    add rax, r13
    movsd xmm3, [r9 + rax * 8]
    
    # Multiply: alpha * A[i * nk + k] * B[k * nj + j]
    movsd xmm4, xmm2
    mulsd xmm4, xmm3
    
    # Load and accumulate into C[i * nj + j]
    mov rax, r12
    imul rax, rsi
    add rax, r13
    movsd xmm5, [rcx + rax * 8]
    addsd xmm5, xmm4
    movsd [rcx + rax * 8], xmm5
    
    inc r13
    jmp .L_j_loop
    
.L_j_end:
    inc r14
    jmp .L_k_loop
    
.L_k_end:
    inc r12
    jmp .L_i_loop
    
.L_i_end:
    # Restore and return
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
