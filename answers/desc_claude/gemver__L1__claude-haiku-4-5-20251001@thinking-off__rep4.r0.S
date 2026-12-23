.text
.globl gemver

gemver:
    # Arguments (System V calling convention):
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8 = u2
    # r9 = v2
    # rsp+8 = w
    # rsp+16 = x
    # rsp+24 = y
    # rsp+32 = z
    
    push rbp
    mov rbp, rsp
    sub rsp, 32
    
    # Save registers
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Get additional arguments from stack
    mov r10, [rbp + 48]     # w
    mov r11, [rbp + 56]     # x
    mov r12, [rbp + 64]     # y
    mov r13, [rbp + 72]     # z
    
    # Save alpha and beta
    movsd [rsp], xmm0       # alpha at rsp+0
    movsd [rsp + 8], xmm1   # beta at rsp+8
    
    # rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
    # r10 = w, r11 = x, r12 = y, r13 = z
    
    # Phase 1: Update A
    # A[i][j] = A[i][j] + u1[i] * v1[j] + u2[i] * v2[j]
    xor r14, r14            # i = 0
    
.loop_i_a:
    cmp r14, rdi
    jge .end_loop_i_a
    
    xor r15, r15            # j = 0
    movsd xmm2, [rdx + r14*8]   # u1[i]
    movsd xmm3, [r8 + r14*8]    # u2[i]
    
.loop_j_a:
    cmp r15, rdi
    jge .end_loop_j_a
    
    # Calculate offset: i*n + j
    mov rax, r14
    imul rax, rdi
    add rax, r15
    
    movsd xmm4, [rsi + rax*8]   # A[i][j]
    movsd xmm5, [rcx + r15*8]   # v1[j]
    movsd xmm6, [r9 + r15*8]    # v2[j]
    
    mulsd xmm5, xmm2            # u1[i] * v1[j]
    mulsd xmm6, xmm3            # u2[i] * v2[j]
    addsd xmm5, xmm6            # u1[i]*v1[j] + u2[i]*v2[j]
    addsd xmm4, xmm5            # A[i][j] + ...
    
    movsd [rsi + rax*8], xmm4   # Store back
    
    inc r15
    jmp .loop_j_a
    
.end_loop_j_a:
    inc r14
    jmp .loop_i_a
    
.end_loop_i_a:
    # Phase 2: x[i] = x[i] + beta * sum(A[j][i] * y[j])
    xor r14, r14            # i = 0
    movsd xmm1, [rsp + 8]   # beta
    
.loop_i_x1:
    cmp r14, rdi
    jge .end_loop_i_x1
    
    xorpd xmm4, xmm4        # sum = 0
    xor r15, r15            # j = 0
    
.loop_j_x1:
    cmp r15, rdi
    jge .end_loop_j_x1
    
    # Calculate offset: j*n + i
    mov rax, r15
    imul rax, rdi
    add rax, r14
    
    movsd xmm5, [rsi + rax*8]   # A[j][i]
    movsd xmm6, [r12 + r15*8]   # y[j]
    mulsd xmm5, xmm6
    addsd xmm4, xmm5
    
    inc r15
    jmp .loop_j_x1
    
.end_loop_j_x1:
    movsd xmm5, [r11 + r14*8]   # x[i]
    mulsd xmm4, xmm1            # beta * sum
    addsd xmm5, xmm4
    movsd [r11 + r14*8], xmm5
    
    inc r14
    jmp .loop_i_x1
    
.end_loop_i_x1:
    # Phase 3: x[i] = x[i] + z[i]
    xor r14, r14
    
.loop_i_x2:
    cmp r14, rdi
    jge .end_loop_i_x2
    
    movsd xmm4, [r11 + r14*8]   # x[i]
    movsd xmm5, [r13 + r14*8]   # z[i]
    addsd xmm4, xmm5
    movsd [r11 + r14*8], xmm4
    
    inc r14
    jmp .loop_i_x2
    
.end_loop_i_x2:
    # Phase 4: w[i] = w[i] + alpha * sum(A[i][j] * x[j])
    xor r14, r14            # i = 0
    movsd xmm0, [rsp]       # alpha
    
.loop_i_w:
    cmp r14, rdi
    jge .end_loop_i_w
    
    xorpd xmm4, xmm4        # sum = 0
    xor r15, r15            # j = 0
    
.loop_j_w:
    cmp r15, rdi
    jge .end_loop_j_w
    
    # Calculate offset: i*n + j
    mov rax, r14
    imul rax, rdi
    add rax, r15
    
    movsd xmm5, [rsi + rax*8]   # A[i][j]
    movsd xmm6, [r11 + r15*8]   # x[j]
    mulsd xmm5, xmm6
    addsd xmm4, xmm5
    
    inc r15
    jmp .loop_j_w
    
.end_loop_j_w:
    movsd xmm5, [r10 + r14*8]   # w[i]
    mulsd xmm4, xmm0            # alpha * sum
    addsd xmm5, xmm4
    movsd [r10 + r14*8], xmm5
    
    inc r14
    jmp .loop_i_w
    
.end_loop_i_w:
    # Restore registers and return
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    
    leave
    ret
