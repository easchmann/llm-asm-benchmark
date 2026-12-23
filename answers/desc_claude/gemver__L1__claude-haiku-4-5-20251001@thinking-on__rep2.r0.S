.globl gemver
gemver:
    push rbp
    mov rbp, rsp
    
    # Save callee-saved registers we use
    push r12
    push r13
    push r14
    
    # Load stack arguments into registers
    mov r10, [rbp+16]  # v2
    mov r11, [rbp+24]  # w
    mov r12, [rbp+32]  # x
    mov r13, [rbp+40]  # y
    mov r14, [rbp+48]  # z
    
    # Register allocation:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rdx = A
    # rcx = u1
    # r8 = v1
    # r9 = u2
    # r10 = v2
    # r11 = w
    # r12 = x
    # r13 = y
    # r14 = z
    
    test rdi, rdi
    jz .L_done
    
    # ====== STEP 1: Update A ======
    xor rsi, rsi  # i = 0
.L_step1_i:
    cmp rsi, rdi
    jge .L_step1_done
    
    movsd xmm2, [rcx + rsi*8]  # u1[i]
    movsd xmm3, [r9 + rsi*8]   # u2[i]
    
    xor rbx, rbx  # j = 0
.L_step1_j:
    cmp rbx, rdi
    jge .L_step1_j_done
    
    # offset = (i*n + j)*8
    mov rax, rsi
    imul rax, rdi
    add rax, rbx
    shl rax, 3
    
    movsd xmm4, [rdx + rax]    # A[i][j]
    movsd xmm5, [r8 + rbx*8]   # v1[j]
    movsd xmm6, [r10 + rbx*8]  # v2[j]
    
    movsd xmm7, xmm2
    mulsd xmm7, xmm5
    addsd xmm4, xmm7
    
    movsd xmm7, xmm3
    mulsd xmm7, xmm6
    addsd xmm4, xmm7
    
    movsd [rdx + rax], xmm4
    
    inc rbx
    jmp .L_step1_j
    
.L_step1_j_done:
    inc rsi
    jmp .L_step1_i
    
.L_step1_done:
    # ====== STEP 2: Update x (first pass) ======
    xor rsi, rsi  # i = 0
.L_step2_i:
    cmp rsi, rdi
    jge .L_step2_done
    
    pxor xmm4, xmm4  # sum = 0.0
    
    xor rbx, rbx  # j = 0
.L_step2_j:
    cmp rbx, rdi
    jge .L_step2_j_done
    
    # offset = (j*n + i)*8
    mov rax, rbx
    imul rax, rdi
    add rax, rsi
    shl rax, 3
    
    movsd xmm5, [rdx + rax]    # A[j][i]
    movsd xmm6, [r13 + rbx*8]  # y[j]
    
    mulsd xmm5, xmm6
    addsd xmm4, xmm5
    
    inc rbx
    jmp .L_step2_j
    
.L_step2_j_done:
    mulsd xmm4, xmm1  # sum *= beta
    
    movsd xmm5, [r12 + rsi*8]
    addsd xmm5, xmm4
    movsd [r12 + rsi*8], xmm5
    
    inc rsi
    jmp .L_step2_i
    
.L_step2_done:
    # ====== STEP 3: Update x (second pass) ======
    xor rsi, rsi
.L_step3_i:
    cmp rsi, rdi
    jge .L_step3_done
    
    movsd xmm4, [r12 + rsi*8]  # x[i]
    movsd xmm5, [r14 + rsi*8]  # z[i]
    addsd xmm4, xmm5
    movsd [r12 + rsi*8], xmm4
    
    inc rsi
    jmp .L_step3_i
    
.L_step3_done:
    # ====== STEP 4: Update w ======
    xor rsi, rsi
.L_step4_i:
    cmp rsi, rdi
    jge .L_step4_done
    
    pxor xmm4, xmm4  # sum = 0.0
    
    xor rbx, rbx
.L_step4_j:
    cmp rbx, rdi
    jge .L_step4_j_done
    
    # offset = (i*n + j)*8
    mov rax, rsi
    imul rax, rdi
    add rax, rbx
    shl rax, 3
    
    movsd xmm5, [rdx + rax]    # A[i][j]
    movsd xmm6, [r12 + rbx*8]  # x[j]
    
    mulsd xmm5, xmm6
    addsd xmm4, xmm5
    
    inc rbx
    jmp .L_step4_j
    
.L_step4_j_done:
    mulsd xmm4, xmm0  # sum *= alpha
    
    movsd xmm5, [r11 + rsi*8]
    addsd xmm5, xmm4
    movsd [r11 + rsi*8], xmm5
    
    inc rsi
    jmp .L_step4_i
    
.L_step4_done:
.L_done:
    pop r14
    pop r13
    pop r12
    pop rbp
    ret
