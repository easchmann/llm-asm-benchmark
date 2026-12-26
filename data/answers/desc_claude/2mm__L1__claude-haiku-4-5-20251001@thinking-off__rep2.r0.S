.globl mm2
.type mm2, @function
mm2:
    # Arguments (System V calling convention):
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # rcx = nl
    # xmm0 = alpha (double)
    # xmm1 = beta (double)
    # r8 = tmp
    # r9 = A
    # r10 = B (from stack)
    # r11 = C (from stack)
    # r12 = D (from stack)
    
    # Retrieve B, C, D from stack
    mov r10, [rsp + 8]   # B
    mov r11, [rsp + 16]  # C
    mov r12, [rsp + 24]  # D
    
    push rbx
    push r13
    push r14
    push r15
    sub rsp, 32
    
    # Save alpha and beta to stack
    movsd [rsp], xmm0    # alpha
    movsd [rsp + 8], xmm1 # beta
    
    # ni in rdi, nj in rsi, nk in rdx, nl in rcx
    # tmp in r8, A in r9, B in r10, C in r11, D in r12
    
    # First loop: compute tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    xor r13, r13         # i = 0
.loop_i_tmp:
    cmp r13, rdi
    jge .done_tmp
    
    xor r14, r14         # j = 0
.loop_j_tmp:
    cmp r14, rsi
    jge .next_i_tmp
    
    # Compute tmp[i][j]
    xorpd xmm2, xmm2    # sum = 0
    xor r15, r15         # k = 0
    
.loop_k_tmp:
    cmp r15, rdx
    jge .end_k_tmp
    
    # A[i][k] is at A + i*nk + k
    mov rax, r13
    imul rax, rdx
    add rax, r15
    movsd xmm3, [r9 + rax*8]
    
    # B[k][j] is at B + k*nj + j
    mov rax, r15
    imul rax, rsi
    add rax, r14
    movsd xmm4, [r10 + rax*8]
    
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    inc r15
    jmp .loop_k_tmp
    
.end_k_tmp:
    # Multiply by alpha
    movsd xmm0, [rsp]    # alpha
    mulsd xmm2, xmm0
    
    # Store in tmp[i][j]
    mov rax, r13
    imul rax, rsi
    add rax, r14
    movsd [r8 + rax*8], xmm2
    
    inc r14
    jmp .loop_j_tmp
    
.next_i_tmp:
    inc r13
    jmp .loop_i_tmp
    
.done_tmp:
    # Second loop: D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
    xor r13, r13         # i = 0
.loop_i_d:
    cmp r13, rdi
    jge .done_d
    
    xor r14, r14         # j = 0
.loop_j_d:
    cmp r14, rcx
    jge .next_i_d
    
    # Get D[i][j]
    mov rax, r13
    imul rax, rcx
    add rax, r14
    movsd xmm5, [r12 + rax*8]
    
    # Multiply by beta
    movsd xmm1, [rsp + 8]
    mulsd xmm5, xmm1
    
    # Compute sum over k
    xorpd xmm2, xmm2
    xor r15, r15
    
.loop_k_d:
    cmp r15, rsi
    jge .end_k_d
    
    # tmp[i][k] is at tmp + i*nj + k
    mov rax, r13
    imul rax, rsi
    add rax, r15
    movsd xmm3, [r8 + rax*8]
    
    # C[k][j] is at C + k*nl + j
    mov rax, r15
    imul rax, rcx
    add rax, r14
    movsd xmm4, [r11 + rax*8]
    
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    inc r15
    jmp .loop_k_d
    
.end_k_d:
    # Add to beta * D[i][j]
    addsd xmm5, xmm2
    
    # Store in D[i][j]
    mov rax, r13
    imul rax, rcx
    add rax, r14
    movsd [r12 + rax*8], xmm5
    
    inc r14
    jmp .loop_j_d
    
.next_i_d:
    inc r13
    jmp .loop_i_d
    
.done_d:
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop rbx
    ret
