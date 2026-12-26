.globl mm2
mm2:
    # Arguments:
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # rcx = nl
    # xmm0 = alpha
    # xmm1 = beta
    # r8 = tmp
    # r9 = A
    # [rsp+8] = B
    # [rsp+16] = C
    # [rsp+24] = D
    
    push rbp
    mov rbp, rsp
    
    # Save callee-saved registers
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Load stack arguments
    mov r10, [rbp + 16]  # B
    mov r11, [rbp + 24]  # C
    mov r12, [rbp + 32]  # D
    
    # First loop: compute tmp = alpha * A * B
    xor r13, r13         # i = 0
.L1_i:
    cmp r13, rdi         # i < ni?
    jge .L1_i_end
    
    xor r14, r14         # j = 0
.L1_j:
    cmp r14, rsi         # j < nj?
    jge .L1_j_end
    
    # tmp[i*nj + j] = 0.0
    pxor xmm2, xmm2      # sum = 0.0
    
    xor r15, r15         # k = 0
.L1_k:
    cmp r15, rdx         # k < nk?
    jge .L1_k_end
    
    # A[i*nk + k]
    mov rax, r13
    imul rax, rdx
    add rax, r15
    movsd xmm3, [r9 + rax*8]
    
    # B[k*nj + j]
    mov rax, r15
    imul rax, rsi
    add rax, r14
    movsd xmm4, [r10 + rax*8]
    
    # sum += alpha * A[i*nk + k] * B[k*nj + j]
    movsd xmm5, xmm0
    mulsd xmm5, xmm3
    mulsd xmm5, xmm4
    addsd xmm2, xmm5
    
    inc r15
    jmp .L1_k
    
.L1_k_end:
    # Store tmp[i*nj + j]
    mov rax, r13
    imul rax, rsi
    add rax, r14
    movsd [r8 + rax*8], xmm2
    
    inc r14
    jmp .L1_j
    
.L1_j_end:
    inc r13
    jmp .L1_i
    
.L1_i_end:
    # Second loop: D = beta * D + tmp * C
    xor r13, r13         # i = 0
.L2_i:
    cmp r13, rdi         # i < ni?
    jge .L2_i_end
    
    xor r14, r14         # j = 0
.L2_j:
    cmp r14, rcx         # j < nl?
    jge .L2_j_end
    
    # D[i*nl + j] *= beta
    mov rax, r13
    imul rax, rcx
    add rax, r14
    movsd xmm2, [r12 + rax*8]
    mulsd xmm2, xmm1
    
    xor r15, r15         # k = 0
.L2_k:
    cmp r15, rsi         # k < nj?
    jge .L2_k_end
    
    # tmp[i*nj + k]
    mov rax, r13
    imul rax, rsi
    add rax, r15
    movsd xmm3, [r8 + rax*8]
    
    # C[k*nl + j]
    mov rax, r15
    imul rax, rcx
    add rax, r14
    movsd xmm4, [r11 + rax*8]
    
    # D[i*nl + j] += tmp[i*nj + k] * C[k*nl + j]
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    inc r15
    jmp .L2_k
    
.L2_k_end:
    # Store D[i*nl + j]
    mov rax, r13
    imul rax, rcx
    add rax, r14
    movsd [r12 + rax*8], xmm2
    
    inc r14
    jmp .L2_j
    
.L2_j_end:
    inc r13
    jmp .L2_i
    
.L2_i_end:
    # Restore registers
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    
    pop rbp
    ret
