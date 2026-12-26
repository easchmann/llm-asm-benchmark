.globl mm3
mm3:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # [rbp + 16] = A, [rbp + 24] = B, [rbp + 32] = F, [rbp + 40] = C, [rbp + 48] = D, [rbp + 56] = G
    
    # First matrix multiplication: E = A * B
    # E is ni x nj, A is ni x nk, B is nk x nj
    mov r12, [rbp + 16]  # A
    mov r13, [rbp + 24]  # B
    
    xor r10, r10         # i = 0
.L1_i:
    cmp r10, rdi         # i < ni?
    jge .L1_done
    
    xor r11, r11         # j = 0
.L1_j:
    cmp r11, rsi         # j < nj?
    jge .L1_j_done
    
    xorpd xmm0, xmm0    # E[i*nj+j] accumulator = 0
    
    xor rbx, rbx         # k = 0
.L1_k:
    cmp rbx, rdx         # k < nk?
    jge .L1_k_done
    
    # Load A[i * nk + k]
    mov rax, r10
    imul rax, rdx
    add rax, rbx
    movsd xmm1, [r12 + rax * 8]
    
    # Load B[k * nj + j]
    mov rax, rbx
    imul rax, rsi
    add rax, r11
    movsd xmm2, [r13 + rax * 8]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc rbx
    jmp .L1_k
    
.L1_k_done:
    # Store E[i * nj + j]
    mov rax, r10
    imul rax, rsi
    add rax, r11
    movsd [r9 + rax * 8], xmm0
    
    inc r11
    jmp .L1_j
    
.L1_j_done:
    inc r10
    jmp .L1_i
    
.L1_done:
    # Second matrix multiplication: F = C * D
    # F is nj x nl, C is nj x nm, D is nm x nl
    mov r12, [rbp + 40]  # C
    mov r13, [rbp + 48]  # D
    mov r14, [rbp + 32]  # F
    
    xor r10, r10         # i = 0
.L2_i:
    cmp r10, rsi         # i < nj?
    jge .L2_done
    
    xor r11, r11         # j = 0
.L2_j:
    cmp r11, rcx         # j < nl?
    jge .L2_j_done
    
    xorpd xmm0, xmm0    # F[i*nl+j] accumulator = 0
    
    xor rbx, rbx         # k = 0
.L2_k:
    cmp rbx, r8          # k < nm?
    jge .L2_k_done
    
    # Load C[i * nm + k]
    mov rax, r10
    imul rax, r8
    add rax, rbx
    movsd xmm1, [r12 + rax * 8]
    
    # Load D[k * nl + j]
    mov rax, rbx
    imul rax, rcx
    add rax, r11
    movsd xmm2, [r13 + rax * 8]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc rbx
    jmp .L2_k
    
.L2_k_done:
    # Store F[i * nl + j]
    mov rax, r10
    imul rax, rcx
    add rax, r11
    movsd [r14 + rax * 8], xmm0
    
    inc r11
    jmp .L2_j
    
.L2_j_done:
    inc r10
    jmp .L2_i
    
.L2_done:
    # Third matrix multiplication: G = E * F
    # G is ni x nl, E is ni x nj, F is nj x nl
    mov r12, [rbp + 56]  # G
    # r14 already has F
    
    xor r10, r10         # i = 0
.L3_i:
    cmp r10, rdi         # i < ni?
    jge .L3_done
    
    xor r11, r11         # j = 0
.L3_j:
    cmp r11, rcx         # j < nl?
    jge .L3_j_done
    
    xorpd xmm0, xmm0    # G[i*nl+j] accumulator = 0
    
    xor rbx, rbx         # k = 0
.L3_k:
    cmp rbx, rsi         # k < nj?
    jge .L3_k_done
    
    # Load E[i * nj + k]
    mov rax, r10
    imul rax, rsi
    add rax, rbx
    movsd xmm1, [r9 + rax * 8]
    
    # Load F[k * nl + j]
    mov rax, rbx
    imul rax, rcx
    add rax, r11
    movsd xmm2, [r14 + rax * 8]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc rbx
    jmp .L3_k
    
.L3_k_done:
    # Store G[i * nl + j]
    mov rax, r10
    imul rax, rcx
    add rax, r11
    movsd [r12 + rax * 8], xmm0
    
    inc r11
    jmp .L3_j
    
.L3_j_done:
    inc r10
    jmp .L3_i
    
.L3_done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
