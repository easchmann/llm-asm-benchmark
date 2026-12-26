.globl gemver
.type gemver, @function
gemver:
    push rbp
    mov rbp, rsp
    
    # Parameters:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8 = u2
    # r9 = v2
    # [rbp+16] = w
    # [rbp+24] = x
    # [rbp+32] = y
    # [rbp+40] = z
    
    # Step 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    xor r10, r10
.L1:
    cmp r10, rdi
    jge .L1_end
    
    movsd xmm2, [rdx + r10*8]
    movsd xmm3, [r8 + r10*8]
    
    xor r11, r11
.L1j:
    cmp r11, rdi
    jge .L1j_end
    
    mov rax, r10
    imul rdi, rax
    add rax, r11
    
    movsd xmm4, [rsi + rax*8]
    movsd xmm5, [rcx + r11*8]
    movsd xmm6, [r9 + r11*8]
    
    movsd xmm7, xmm2
    mulsd xmm5, xmm7
    addsd xmm4, xmm7
    
    movsd xmm7, xmm3
    mulsd xmm6, xmm7
    addsd xmm4, xmm7
    
    movsd [rsi + rax*8], xmm4
    
    inc r11
    jmp .L1j
.L1j_end:
    
    inc r10
    jmp .L1
.L1_end:
    
    # Step 2: x[i] += beta * sum_j(A[j*n+i] * y[j])
    mov r10, [rbp+24]
    mov r11, [rbp+32]
    
    xor r12, r12
.L2:
    cmp r12, rdi
    jge .L2_end
    
    movsd xmm2, [r10 + r12*8]
    xorpd xmm3, xmm3
    
    xor r13, r13
.L2j:
    cmp r13, rdi
    jge .L2j_end
    
    mov rax, r13
    imul rdi, rax
    add rax, r12
    
    movsd xmm4, [rsi + rax*8]
    movsd xmm5, [r11 + r13*8]
    mulsd xmm5, xmm4
    addsd xmm3, xmm4
    
    inc r13
    jmp .L2j
.L2j_end:
    
    mulsd xmm1, xmm3
    addsd xmm2, xmm3
    movsd [r10 + r12*8], xmm2
    
    inc r12
    jmp .L2
.L2_end:
    
    # Step 3: x[i] += z[i]
    mov r10, [rbp+24]
    mov r11, [rbp+40]
    
    xor r12, r12
.L3:
    cmp r12, rdi
    jge .L3_end
    
    movsd xmm2, [r10 + r12*8]
    movsd xmm3, [r11 + r12*8]
    addsd xmm2, xmm3
    movsd [r10 + r12*8], xmm2
    
    inc r12
    jmp .L3
.L3_end:
    
    # Step 4: w[i] += alpha * sum_j(A[i*n+j] * x[j])
    mov r10, [rbp+16]
    mov r11, [rbp+24]
    
    xor r12, r12
.L4:
    cmp r12, rdi
    jge .L4_end
    
    movsd xmm2, [r10 + r12*8]
    xorpd xmm3, xmm3
    
    xor r13, r13
.L4j:
    cmp r13, rdi
    jge .L4j_end
    
    mov rax, r12
    imul rdi, rax
    add rax, r13
    
    movsd xmm4, [rsi + rax*8]
    movsd xmm5, [r11 + r13*8]
    mulsd xmm5, xmm4
    addsd xmm3, xmm4
    
    inc r13
    jmp .L4j
.L4j_end:
    
    mulsd xmm0, xmm3
    addsd xmm2, xmm3
    movsd [r10 + r12*8], xmm2
    
    inc r12
    jmp .L4
.L4_end:
    
    pop rbp
    ret
