.globl gemver

gemver:
    # Arguments (System V AMD64 ABI):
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
    
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Load remaining arguments from stack
    mov r10, [rsp+48]       # w
    mov r11, [rsp+56]       # x
    mov r12, [rsp+64]       # y
    mov r13, [rsp+72]       # z
    
    # Save alpha and beta
    movsd xmm4, xmm0        # alpha
    movsd xmm5, xmm1        # beta
    
    # Step 1: A = A + u1*v1^T + u2*v2^T
    xor r14, r14            # i = 0
    
.L1:
    cmp r14, rdi
    jge .L2
    
    movsd xmm6, [rdx + r14*8]   # u1[i]
    movsd xmm7, [r8 + r14*8]    # u2[i]
    
    xor r15, r15            # j = 0
    
.L1_inner:
    cmp r15, rdi
    jge .L1_next
    
    # A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
    mov rax, r14
    imul rax, rdi
    add rax, r15            # offset = i*n + j
    
    movsd xmm8, [rsi + rax*8]  # A[i,j]
    
    movsd xmm9, [rcx + r15*8]   # v1[j]
    movsd xmm10, [r9 + r15*8]   # v2[j]
    
    movsd xmm11, xmm6
    mulsd xmm11, xmm9       # u1[i] * v1[j]
    
    movsd xmm12, xmm7
    mulsd xmm12, xmm10      # u2[i] * v2[j]
    
    addsd xmm11, xmm12
    addsd xmm8, xmm11
    
    movsd [rsi + rax*8], xmm8
    
    inc r15
    jmp .L1_inner
    
.L1_next:
    inc r14
    jmp .L1

.L2:
    # Step 2: x = x + beta*A^T*y + z
    xor r14, r14            # j = 0
    
.L2_loop:
    cmp r14, rdi
    jge .L3
    
    # Compute sum = A^T[j, :] * y[:] = sum_i A[i,j] * y[i]
    xorpd xmm6, xmm6        # sum = 0
    xor r15, r15            # i = 0
    
.L2_inner:
    cmp r15, rdi
    jge .L2_end
    
    mov rax, r15
    imul rax, rdi
    add rax, r14            # offset = i*n + j
    
    movsd xmm7, [rsi + rax*8]  # A[i,j]
    movsd xmm8, [r12 + r15*8]  # y[i]
    
    mulsd xmm7, xmm8
    addsd xmm6, xmm7
    
    inc r15
    jmp .L2_inner
    
.L2_end:
    # x[j] += beta * sum + z[j]
    movsd xmm7, xmm5        # beta
    mulsd xmm7, xmm6        # beta * sum
    
    movsd xmm8, [r13 + r14*8]  # z[j]
    addsd xmm7, xmm8
    
    mov rax, r14
    movsd xmm8, [r11 + rax*8]  # x[j]
    addsd xmm8, xmm7
    movsd [r11 + rax*8], xmm8
    
    inc r14
    jmp .L2_loop

.L3:
    # Step 3: w = w + alpha*A*x
    xor r14, r14            # i = 0
    
.L3_loop:
    cmp r14, rdi
    jge .Ldone
    
    # Compute sum = A[i, :] * x[:] = sum_j A[i,j] * x[j]
    xorpd xmm6, xmm6        # sum = 0
    xor r15, r15            # j = 0
    
.L3_inner:
    cmp r15, rdi
    jge .L3_end
    
    mov rax, r14
    imul rax, rdi
    add rax, r15            # offset = i*n + j
    
    movsd xmm7, [rsi + rax*8]  # A[i,j]
    movsd xmm8, [r11 + r15*8]  # x[j]
    
    mulsd xmm7, xmm8
    addsd xmm6, xmm7
    
    inc r15
    jmp .L3_inner
    
.L3_end:
    # w[i] += alpha * sum
    movsd xmm7, xmm4        # alpha
    mulsd xmm7, xmm6        # alpha * sum
    
    mov rax, r14
    movsd xmm8, [r10 + rax*8]  # w[i]
    addsd xmm8, xmm7
    movsd [r10 + rax*8], xmm8
    
    inc r14
    jmp .L3_loop

.Ldone:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
