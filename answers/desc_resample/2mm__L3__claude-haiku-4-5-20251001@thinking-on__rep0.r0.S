.globl mm2
mm2:
    push r12
    push r13
    push r14
    push r15
    
    mov r10, [rsp + 40]  # r10 = B
    mov r11, [rsp + 48]  # r11 = C
    mov r12, [rsp + 56]  # r12 = D
    
    # First loop: compute tmp = alpha * (A * B)
    # tmp[i*nj + j] = alpha * sum_k(A[i*nk + k] * B[k*nj + j])
    xor r13, r13         # i = 0
    
loop_i_1:
    cmp r13, rdi
    jge end_i_1
    
    xor r14, r14         # j = 0
    
loop_j_1:
    cmp r14, rsi
    jge end_j_1
    
    xorpd xmm2, xmm2     # sum = 0.0
    xor r15, r15         # k = 0
    
loop_k_1:
    cmp r15, rdx
    jge end_k_1
    
    # Load A[i*nk + k]
    mov rax, r13
    imul rax, rdx
    add rax, r15
    movsd xmm3, [r9 + rax*8]
    
    # Load B[k*nj + j]
    mov rax, r15
    imul rax, rsi
    add rax, r14
    movsd xmm4, [r10 + rax*8]
    
    # Accumulate
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    inc r15
    jmp loop_k_1
    
end_k_1:
    # Store tmp[i*nj + j] = alpha * sum
    mulsd xmm2, xmm0
    
    mov rax, r13
    imul rax, rsi
    add rax, r14
    movsd [r8 + rax*8], xmm2
    
    inc r14
    jmp loop_j_1
    
end_j_1:
    inc r13
    jmp loop_i_1
    
end_i_1:
    
    # Second loop: compute D = beta * D + tmp * C
    # D[i*nl + l] = beta * D[i*nl + l] + sum_j(tmp[i*nj + j] * C[j*nl + l])
    xor r13, r13         # i = 0
    
loop_i_2:
    cmp r13, rdi
    jge end_i_2
    
    xor r14, r14         # l = 0
    
loop_l_2:
    cmp r14, rcx
    jge end_l_2
    
    xorpd xmm2, xmm2     # result = 0.0
    xor r15, r15         # j = 0
    
loop_j_2:
    cmp r15, rsi
    jge end_j_2
    
    # Load tmp[i*nj + j]
    mov rax, r13
    imul rax, rsi
    add rax, r15
    movsd xmm3, [r8 + rax*8]
    
    # Load C[j*nl + l]
    mov rax, r15
    imul rax, rcx
    add rax, r14
    movsd xmm4, [r11 + rax*8]
    
    # Accumulate
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    inc r15
    jmp loop_j_2
    
end_j_2:
    # Compute D[i*nl + l] = beta * D[i*nl + l] + result
    mov rax, r13
    imul rax, rcx
    add rax, r14
    
    movsd xmm3, [r12 + rax*8]
    mulsd xmm3, xmm1
    addsd xmm3, xmm2
    movsd [r12 + rax*8], xmm3
    
    inc r14
    jmp loop_l_2
    
end_l_2:
    inc r13
    jmp loop_i_2
    
end_i_2:
    
    pop r15
    pop r14
    pop r13
    pop r12
    ret
