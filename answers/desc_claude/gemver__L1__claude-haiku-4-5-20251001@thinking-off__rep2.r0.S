.globl gemver

.section .text
.align 16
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
    # Stack: w, x, y, z (in order)
    
    push rbp
    mov rbp, rsp
    sub rsp, 64
    
    # Save callee-saved registers
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Save alpha and beta
    movsd [rsp - 8], xmm0    # alpha
    movsd [rsp - 16], xmm1   # beta
    
    sub rsp, 16
    
    # Load remaining arguments from stack
    mov r10, [rbp + 16]      # w
    mov r11, [rbp + 24]      # x
    mov r12, [rbp + 32]      # y
    mov r13, [rbp + 40]      # z
    
    # rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
    # r10 = w, r11 = x, r12 = y, r13 = z
    
    mov r14, rdi             # r14 = n
    xor r15, r15             # r15 = i counter
    
    # Step 1: Update A[i][j] <- A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
    cmp r14, 0
    je step2
    
loop_i_update_A:
    cmp r15, r14
    jge step2
    
    movsd xmm2, [rdx + r15*8]  # u1[i]
    movsd xmm3, [r8 + r15*8]   # u2[i]
    
    xor rbx, rbx             # j counter
    
loop_j_update_A:
    cmp rbx, r14
    jge next_i_update_A
    
    # Calculate offset: i*n + j
    mov rax, r15
    imul rax, r14
    add rax, rbx
    
    movsd xmm4, [rsi + rax*8]      # A[i*n + j]
    movsd xmm5, [rcx + rbx*8]      # v1[j]
    movsd xmm6, [r9 + rbx*8]       # v2[j]
    
    mulsd xmm5, xmm2               # u1[i] * v1[j]
    mulsd xmm6, xmm3               # u2[i] * v2[j]
    addsd xmm4, xmm5
    addsd xmm4, xmm6
    
    movsd [rsi + rax*8], xmm4      # A[i*n + j] = result
    
    inc rbx
    jmp loop_j_update_A
    
next_i_update_A:
    inc r15
    jmp loop_i_update_A
    
    # Step 2: x[i] <- x[i] + beta * sum_j(A[j][i] * y[j])
step2:
    movsd xmm1, [rsp - 16]   # beta
    xor r15, r15
    
loop_i_step2:
    cmp r15, r14
    jge step3
    
    xorpd xmm4, xmm4         # sum = 0
    xor rbx, rbx             # j counter
    
loop_j_step2:
    cmp rbx, r14
    jge next_i_step2
    
    # Calculate offset: j*n + i
    mov rax, rbx
    imul rax, r14
    add rax, r15
    
    movsd xmm5, [rsi + rax*8]      # A[j*n + i] = A[j][i]
    movsd xmm6, [r12 + rbx*8]      # y[j]
    
    mulsd xmm5, xmm6
    addsd xmm4, xmm5
    
    inc rbx
    jmp loop_j_step2
    
next_i_step2:
    movsd xmm5, [r11 + r15*8]      # x[i]
    mulsd xmm4, xmm1               # beta * sum
    addsd xmm5, xmm4
    movsd [r11 + r15*8], xmm5
    
    inc r15
    jmp loop_i_step2
    
    # Step 3: x[i] <- x[i] + z[i]
step3:
    xor r15, r15
    
loop_i_step3:
    cmp r15, r14
    jge step4
    
    movsd xmm4, [r11 + r15*8]      # x[i]
    movsd xmm5, [r13 + r15*8]      # z[i]
    addsd xmm4, xmm5
    movsd [r11 + r15*8], xmm4
    
    inc r15
    jmp loop_i_step3
    
    # Step 4: w[i] <- w[i] + alpha * sum_j(A[i][j] * x[j])
step4:
    movsd xmm0, [rsp - 8]    # alpha
    xor r15, r15
    
loop_i_step4:
    cmp r15, r14
    jge done
    
    xorpd xmm4, xmm4         # sum = 0
    xor rbx, rbx             # j counter
    
loop_j_step4:
    cmp rbx, r14
    jge next_i_step4
    
    # Calculate offset: i*n + j
    mov rax, r15
    imul rax, r14
    add rax, rbx
    
    movsd xmm5, [rsi + rax*8]      # A[i*n + j]
    movsd xmm6, [r11 + rbx*8]      # x[j]
    
    mulsd xmm5, xmm6
    addsd xmm4, xmm5
    
    inc rbx
    jmp loop_j_step4
    
next_i_step4:
    movsd xmm5, [r10 + r15*8]      # w[i]
    mulsd xmm4, xmm0               # alpha * sum
    addsd xmm5, xmm4
    movsd [r10 + r15*8], xmm5
    
    inc r15
    jmp loop_i_step4
    
done:
    add rsp, 16
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    mov rsp, rbp
    pop rbp
    ret
