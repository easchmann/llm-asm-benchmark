.globl gemver
gemver:
    # Arguments:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8 = u2
    # r9 = v2
    # [rsp+8] = w
    # [rsp+16] = x
    # [rsp+24] = y
    # [rsp+32] = z
    
    push rbp
    mov rbp, rsp
    push r12
    push r13
    push r14
    push r15
    
    # Load stack arguments into saved registers
    # Stack layout after 4 pushes: [rsp+48]=w, [rsp+56]=x, [rsp+64]=y, [rsp+72]=z
    mov r12, [rsp + 48]  # r12 = w
    mov r13, [rsp + 56]  # r13 = x
    mov r14, [rsp + 64]  # r14 = y
    mov r15, [rsp + 72]  # r15 = z
    
    # First loop: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    xor r10, r10
.L1_outer:
    cmp r10, rdi
    jge .L1_done
    
    # Load u1[i] and u2[i]
    mov rax, r10
    shl rax, 3
    movsd xmm2, [rdx + rax]
    movsd xmm3, [r8 + rax]
    
    xor r11, r11
.L1_inner:
    cmp r11, rdi
    jge .L1_next_i
    
    # Calculate A[i*n+j] offset
    mov rax, r10
    imul rax, rdi
    add rax, r11
    shl rax, 3
    
    movsd xmm4, [rsi + rax]
    
    # Load v1[j] and v2[j]
    mov rbx, r11
    shl rbx, 3
    movsd xmm5, [rcx + rbx]
    movsd xmm6, [r9 + rbx]
    
    # A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    movsd xmm7, xmm2
    mulsd xmm7, xmm5
    movsd xmm8, xmm3
    mulsd xmm8, xmm6
    addsd xmm7, xmm8
    addsd xmm4, xmm7
    
    movsd [rsi + rax], xmm4
    
    inc r11
    jmp .L1_inner
    
.L1_next_i:
    inc r10
    jmp .L1_outer
    
.L1_done:
    # Second loop: x[i] += beta * sum(A[j*n+i] * y[j])
    xor r10, r10
.L2_outer:
    cmp r10, rdi
    jge .L2_done
    
    mov rax, r10
    shl rax, 3
    movsd xmm2, [r13 + rax]
    
    xorpd xmm4, xmm4
    
    xor r11, r11
.L2_inner:
    cmp r11, rdi
    jge .L2_next_i
    
    # Calculate A[j*n+i] offset
    mov rax, r11
    imul rax, rdi
    add rax, r10
    shl rax, 3
    
    movsd xmm5, [rsi + rax]
    
    mov rbx, r11
    shl rbx, 3
    movsd xmm6, [r14 + rbx]
    
    mulsd xmm5, xmm6
    addsd xmm4, xmm5
    
    inc r11
    jmp .L2_inner
    
.L2_next_i:
    mulsd xmm4, xmm1
    addsd xmm2, xmm4
    
    mov rax, r10
    shl rax, 3
    movsd [r13 + rax], xmm2
    
    inc r10
    jmp .L2_outer
    
.L2_done:
    # Third loop: x[i] += z[i]
    xor r10, r10
.L3_loop:
    cmp r10, rdi
    jge .L3_done
    
    mov rax, r10
    shl rax, 3
    
    movsd xmm2, [r13 + rax]
    movsd xmm3, [r15 + rax]
    
    addsd xmm2, xmm3
    movsd [r13 + rax], xmm2
    
    inc r10
    jmp .L3_loop
    
.L3_done:
    # Fourth loop: w[i] += alpha * sum(A[i*n+j] * x[j])
    xor r10, r10
.L4_outer:
    cmp r10, rdi
    jge .L4_done
    
    mov rax, r10
    shl rax, 3
    movsd xmm2, [r12 + rax]
    
    xorpd xmm4, xmm4
    
    xor r11, r11
.L4_inner:
    cmp r11, rdi
    jge .L4_next_i
    
    # Calculate A[i*n+j] offset
    mov rax, r10
    imul rax, rdi
    add rax, r11
    shl rax, 3
    
    movsd xmm5, [rsi + rax]
    
    mov rbx, r11
    shl rbx, 3
    movsd xmm6, [r13 + rbx]
    
    mulsd xmm5, xmm6
    addsd xmm4, xmm5
    
    inc r11
    jmp .L4_inner
    
.L4_next_i:
    mulsd xmm4, xmm0
    addsd xmm2, xmm4
    
    mov rax, r10
    shl rax, 3
    movsd [r12 + rax], xmm2
    
    inc r10
    jmp .L4_outer
    
.L4_done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    ret
