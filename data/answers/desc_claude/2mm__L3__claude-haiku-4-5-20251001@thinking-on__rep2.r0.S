.globl mm2
.text

mm2:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # rbp+16 = tmp, rbp+24 = A, rbp+32 = B, rbp+40 = C, rbp+48 = D
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 32
    
    # Save alpha and beta in xmm6 and xmm7 (caller-saved)
    movsd xmm6, xmm0
    movsd xmm7, xmm1
    
    # Load array pointers
    mov r8, [rbp+16]   # r8 = tmp
    mov r9, [rbp+24]   # r9 = A
    mov r10, [rbp+32]  # r10 = B
    mov r11, [rbp+40]  # r11 = C
    mov r12, [rbp+48]  # r12 = D
    
    # Step 1: Compute tmp = alpha * (A * B)
    xor r13, r13       # i = 0
.L_i1:
    cmp r13, rdi
    jge .L_i1_end
    
    xor r14, r14       # j = 0
.L_j1:
    cmp r14, rsi
    jge .L_j1_end
    
    # Compute sum = sum_k(A[i*nk+k] * B[k*nj+j])
    pxor xmm2, xmm2    # sum = 0
    xor r15, r15       # k = 0
.L_k1:
    cmp r15, rdx
    jge .L_k1_end
    
    # Load A[i*nk+k]
    mov rax, r13
    imul rax, rdx
    add rax, r15
    movsd xmm3, [r9 + rax*8]
    
    # Load B[k*nj+j]
    mov rax, r15
    imul rax, rsi
    add rax, r14
    movsd xmm4, [r10 + rax*8]
    
    # sum += A[i*nk+k] * B[k*nj+j]
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    inc r15
    jmp .L_k1
.L_k1_end:
    
    # tmp[i*nj+j] = alpha * sum
    mulsd xmm2, xmm6
    mov rax, r13
    imul rax, rsi
    add rax, r14
    movsd [r8 + rax*8], xmm2
    
    inc r14
    jmp .L_j1
.L_j1_end:
    
    inc r13
    jmp .L_i1
.L_i1_end:
    
    # Step 2: Compute D = beta * D + (tmp * C)
    xor r13, r13       # i = 0
.L_i2:
    cmp r13, rdi
    jge .L_i2_end
    
    xor r14, r14       # j = 0
.L_j2:
    cmp r14, rcx
    jge .L_j2_end
    
    # Load beta * D[i*nl+j]
    mov rax, r13
    imul rax, rcx
    add rax, r14
    movsd xmm2, [r12 + rax*8]
    mulsd xmm2, xmm7
    
    # Compute sum = sum_k(tmp[i*nj+k] * C[k*nl+j])
    pxor xmm3, xmm3    # sum = 0
    xor r15, r15       # k = 0
.L_k2:
    cmp r15, rsi
    jge .L_k2_end
    
    # Load tmp[i*nj+k]
    mov rax, r13
    imul rax, rsi
    add rax, r15
    movsd xmm4, [r8 + rax*8]
    
    # Load C[k*nl+j]
    mov rax, r15
    imul rax, rcx
    add rax, r14
    movsd xmm5, [r11 + rax*8]
    
    # sum += tmp[i*nj+k] * C[k*nl+j]
    mulsd xmm4, xmm5
    addsd xmm3, xmm4
    
    inc r15
    jmp .L_k2
.L_k2_end:
    
    # D[i*nl+j] = beta * D[i*nl+j] + sum
    addsd xmm2, xmm3
    mov rax, r13
    imul rax, rcx
    add rax, r14
    movsd [r12 + rax*8], xmm2
    
    inc r14
    jmp .L_j2
.L_j2_end:
    
    inc r13
    jmp .L_i2
.L_i2_end:
    
    # Restore and return
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
