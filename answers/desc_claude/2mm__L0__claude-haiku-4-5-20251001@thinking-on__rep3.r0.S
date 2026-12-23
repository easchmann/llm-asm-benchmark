.globl mm2
.type mm2, @function
mm2:
    push rbp
    mov rbp, rsp
    push r12
    push r13
    push r14
    push r15
    
    # Get stack arguments
    # [rbp + 16] = B
    # [rbp + 24] = C
    # [rbp + 32] = D
    mov r10, [rbp + 16]
    mov r11, [rbp + 24]
    mov r12, [rbp + 32]
    
    # First loop: tmp = alpha * A * B
    xor r13, r13         # i = 0
.L1_i_loop:
    cmp r13, rdi         # i < ni
    jge .L1_i_end
    
    xor r14, r14         # j = 0
.L1_j_loop:
    cmp r14, rsi         # j < nj
    jge .L1_j_end
    
    pxor xmm4, xmm4      # accumulator = 0.0
    xor r15, r15         # k = 0
    
.L1_k_loop:
    cmp r15, rdx         # k < nk
    jge .L1_k_end
    
    # Load A[i*nk + k]
    mov rax, r13
    imul rax, rdx
    add rax, r15
    movsd xmm2, [r9 + rax*8]
    
    # Load B[k*nj + j]
    mov rax, r15
    imul rax, rsi
    add rax, r14
    movsd xmm3, [r10 + rax*8]
    
    # accumulator += alpha * A[i*nk + k] * B[k*nj + j]
    mulsd xmm2, xmm0     # xmm2 *= alpha
    mulsd xmm2, xmm3     # xmm2 *= B[k*nj + j]
    addsd xmm4, xmm2
    
    inc r15
    jmp .L1_k_loop
    
.L1_k_end:
    # Store tmp[i*nj + j]
    mov rax, r13
    imul rax, rsi
    add rax, r14
    movsd [r8 + rax*8], xmm4
    
    inc r14
    jmp .L1_j_loop
    
.L1_j_end:
    inc r13
    jmp .L1_i_loop
    
.L1_i_end:
    
    # Second loop: D = beta * D + tmp * C
    xor r13, r13         # i = 0
.L2_i_loop:
    cmp r13, rdi         # i < ni
    jge .L2_i_end
    
    xor r14, r14         # j = 0
.L2_j_loop:
    cmp r14, rcx         # j < nl
    jge .L2_j_end
    
    # Load D[i*nl + j]
    mov rax, r13
    imul rax, rcx
    add rax, r14
    movsd xmm4, [r12 + rax*8]
    
    # D[i*nl + j] *= beta
    mulsd xmm4, xmm1
    
    # Inner loop: accumulate tmp[i*nj + k] * C[k*nl + j]
    xor r15, r15         # k = 0
    
.L2_k_loop:
    cmp r15, rsi         # k < nj
    jge .L2_k_end
    
    # Load tmp[i*nj + k]
    mov rax, r13
    imul rax, rsi
    add rax, r15
    movsd xmm2, [r8 + rax*8]
    
    # Load C[k*nl + j]
    mov rax, r15
    imul rax, rcx
    add rax, r14
    movsd xmm3, [r11 + rax*8]
    
    # D[i*nl + j] += tmp[i*nj + k] * C[k*nl + j]
    mulsd xmm2, xmm3
    addsd xmm4, xmm2
    
    inc r15
    jmp .L2_k_loop
    
.L2_k_end:
    # Store D[i*nl + j]
    mov rax, r13
    imul rax, rcx
    add rax, r14
    movsd [r12 + rax*8], xmm4
    
    inc r14
    jmp .L2_j_loop
    
.L2_j_end:
    inc r13
    jmp .L2_i_loop
    
.L2_i_end:
    
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    ret
