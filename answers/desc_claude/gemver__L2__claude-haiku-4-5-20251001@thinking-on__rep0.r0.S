.globl gemver

gemver:
    # Parameters (System V calling convention):
    # rdi = n
    # xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
    # [rsp+8] = w, [rsp+16] = x, [rsp+24] = y, [rsp+32] = z
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Load stack arguments into registers
    mov r10, [rbp + 16]  # w
    mov r11, [rbp + 24]  # x
    mov r12, [rbp + 32]  # y
    mov r13, [rbp + 40]  # z
    
    # Save alpha and beta on local stack
    sub rsp, 16
    movsd [rsp], xmm0    # alpha at [rsp]
    movsd [rsp+8], xmm1  # beta at [rsp+8]
    
    # Step 1: A = A + u1*v1^T + u2*v2^T
    xor r14, r14         # i = 0
.L1_loop_i:
    cmp r14, rdi
    jge .L1_end
    
    mov rax, r14
    imul rax, rdi        # rax = i*n
    
    movsd xmm2, [rdx + r14*8]  # u1[i]
    movsd xmm3, [r8 + r14*8]   # u2[i]
    
    xor r15, r15         # j = 0
.L1_loop_j:
    cmp r15, rdi
    jge .L1_loop_j_end
    
    movsd xmm4, [rcx + r15*8]   # v1[j]
    movsd xmm5, [r9 + r15*8]    # v2[j]
    
    mov rbx, rax
    add rbx, r15         # rbx = i*n+j
    
    movsd xmm6, [rsi + rbx*8]   # A[i*n+j]
    
    movsd xmm7, xmm2
    mulsd xmm7, xmm4     # u1[i]*v1[j]
    addsd xmm6, xmm7
    
    movsd xmm7, xmm3
    mulsd xmm7, xmm5     # u2[i]*v2[j]
    addsd xmm6, xmm7
    
    movsd [rsi + rbx*8], xmm6
    
    inc r15
    jmp .L1_loop_j
    
.L1_loop_j_end:
    inc r14
    jmp .L1_loop_i
.L1_end:
    
    # Step 2: x = x + beta*A^T*y + z
    movsd xmm0, [rsp+8]  # beta
    
    xor r14, r14         # i = 0
.L2_loop_i:
    cmp r14, rdi
    jge .L2_end
    
    xorpd xmm4, xmm4     # temp = 0.0
    
    xor r15, r15         # j = 0
.L2_loop_j:
    cmp r15, rdi
    jge .L2_loop_j_end
    
    mov rax, r15
    imul rax, rdi        # rax = j*n
    add rax, r14         # rax = j*n+i
    
    movsd xmm5, [rsi + rax*8]   # A[j*n+i]
    movsd xmm6, [r12 + r15*8]   # y[j]
    mulsd xmm5, xmm6
    addsd xmm4, xmm5
    
    inc r15
    jmp .L2_loop_j
    
.L2_loop_j_end:
    mulsd xmm4, xmm0     # beta*temp
    addsd xmm4, [r13 + r14*8]  # +z[i]
    addsd xmm4, [r11 + r14*8]  # +x[i]
    movsd [r11 + r14*8], xmm4
    
    inc r14
    jmp .L2_loop_i
.L2_end:
    
    # Step 3: w = w + alpha*A*x
    movsd xmm0, [rsp]   # alpha
    
    xor r14, r14         # i = 0
.L3_loop_i:
    cmp r14, rdi
    jge .L3_end
    
    mov rax, r14
    imul rax, rdi        # rax = i*n
    
    xorpd xmm4, xmm4     # temp = 0.0
    
    xor r15, r15         # j = 0
.L3_loop_j:
    cmp r15, rdi
    jge .L3_loop_j_end
    
    mov rbx, rax
    add rbx, r15         # rbx = i*n+j
    
    movsd xmm5, [rsi + rbx*8]   # A[i*n+j]
    movsd xmm6, [r11 + r15*8]   # x[j]
    mulsd xmm5, xmm6
    addsd xmm4, xmm5
    
    inc r15
    jmp .L3_loop_j
    
.L3_loop_j_end:
    mulsd xmm4, xmm0     # alpha*temp
    addsd xmm4, [r10 + r14*8]  # +w[i]
    movsd [r10 + r14*8], xmm4
    
    inc r14
    jmp .L3_loop_i
.L3_end:
    
    # Cleanup
    add rsp, 16
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
