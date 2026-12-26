.globl mm2
mm2:
    push rbp
    mov rbp, rsp
    push r12
    push r13
    push r14
    push r15
    
    # Load pointers from stack
    # [rbp+16] = B, [rbp+24] = C, [rbp+32] = D
    mov r10, [rbp+16]   # B
    mov r11, [rbp+24]   # C
    mov r12, [rbp+32]   # D
    
    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A
    
    # ======== First Loop: tmp = alpha * A * B ========
    xor r13, r13        # i = 0
.L1_i:
    cmp r13, rdi
    jge .L1_i_end
    
    xor r14, r14        # j = 0
.L1_j:
    cmp r14, rsi
    jge .L1_j_end
    
    pxor xmm2, xmm2     # accumulator = 0.0
    xor r15, r15        # k = 0
.L1_k:
    cmp r15, rdx
    jge .L1_k_end
    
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
    
    # accumulator += alpha * A[i*nk+k] * B[k*nj+j]
    mulsd xmm3, xmm0
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    inc r15
    jmp .L1_k
.L1_k_end:
    
    # Store tmp[i*nj + j] = accumulator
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
    
    # ======== Second Loop: D = beta*D + tmp*C ========
    xor r13, r13        # i = 0
.L2_i:
    cmp r13, rdi
    jge .L2_i_end
    
    xor r14, r14        # j = 0
.L2_j:
    cmp r14, rcx
    jge .L2_j_end
    
    # Calculate D[i*nl + j] address
    mov rax, r13
    imul rax, rcx
    add rax, r14
    
    # D[i*nl + j] *= beta
    movsd xmm2, [r12 + rax*8]
    mulsd xmm2, xmm1
    movsd [r12 + rax*8], xmm2
    
    xor r15, r15        # k = 0
.L2_k:
    cmp r15, rsi
    jge .L2_k_end
    
    # Load tmp[i*nj + k]
    mov rax, r13
    imul rax, rsi
    add rax, r15
    movsd xmm3, [r8 + rax*8]
    
    # Load C[k*nl + j]
    mov rax, r15
    imul rax, rcx
    add rax, r14
    movsd xmm4, [r11 + rax*8]
    
    # Multiply and add to D[i*nl+j]
    mulsd xmm3, xmm4
    
    mov rax, r13
    imul rax, rcx
    add rax, r14
    movsd xmm2, [r12 + rax*8]
    addsd xmm2, xmm3
    movsd [r12 + rax*8], xmm2
    
    inc r15
    jmp .L2_k
.L2_k_end:
    inc r14
    jmp .L2_j
.L2_j_end:
    inc r13
    jmp .L2_i
.L2_i_end:
    
    # Epilogue
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    ret
