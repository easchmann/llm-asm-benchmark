.globl gemm

gemm:
    # Arguments:
    # rdi = ni (rows in A and C)
    # rsi = nj (cols in B and C)
    # rdx = nk (cols in A, rows in B)
    # xmm0 = alpha
    # xmm1 = beta
    # rcx = C pointer
    # r8 = A pointer
    # r9 = B pointer
    
    push r12
    push r13
    push r14
    
    mov r13, rsi            # r13 = nj
    mov r14, rdx            # r14 = nk
    
    xor r10, r10            # i = 0
.L_i_loop:
    cmp r10, rdi
    jge .L_i_end
    
    xor r11, r11            # j = 0
.L_j_loop:
    cmp r11, r13
    jge .L_j_end
    
    # Compute index in C: i * nj + j
    mov rax, r10
    imul rax, r13
    add rax, r11
    
    # Load C[i,j] and multiply by beta
    movsd xmm3, [rcx + rax*8]
    mulsd xmm3, xmm1
    
    xor r12, r12            # k = 0
.L_k_loop:
    cmp r12, r14
    jge .L_k_end
    
    # Load A[i,k]
    mov rax, r10
    imul rax, r14
    add rax, r12
    movsd xmm4, [r8 + rax*8]
    
    # Load B[k,j]
    mov rax, r12
    imul rax, r13
    add rax, r11
    movsd xmm5, [r9 + rax*8]
    
    # Compute alpha * A[i,k] * B[k,j]
    mulsd xmm4, xmm5
    mulsd xmm4, xmm0
    
    # Accumulate into C[i,j]
    addsd xmm3, xmm4
    
    inc r12
    jmp .L_k_loop
    
.L_k_end:
    # Store result C[i,j]
    mov rax, r10
    imul rax, r13
    add rax, r11
    movsd [rcx + rax*8], xmm3
    
    inc r11
    jmp .L_j_loop
    
.L_j_end:
    inc r10
    jmp .L_i_loop
    
.L_i_end:
    pop r14
    pop r13
    pop r12
    ret
