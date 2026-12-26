.intel_syntax noprefix
.text
.globl syrk
syrk:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 8
            
    # Save arguments
    # rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta
    # rcx = C, r8 = A  -- Use registers or stack
    # SysV: rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A
    
    mov r12, rdi    # r12 = n
    mov r13, rsi    # r13 = m
    mov r14, rdx    # r14 = C
    mov r15, rcx    # r15 = A
    
    # Broadcast alpha and beta
    vbroadcastsd ymm0, xmm0   # ymm0 = alpha
    vbroadcastsd ymm1, xmm1   # ymm1 = beta
    
    xor r8, r8      # i = 0

.L_row_loop:
    cmp r8, r12     # if i >= n
    jge .L_done
    
    # Compute address of A[i, :] = A + i*m*8
    mov rax, r8
    imul rax, r13   # i * m
    lea r9, [r15 + rax*8]   # r9 = &A[i, 0]
    
    # Compute address of C[i, :] = C + i*n*8
    mov rax, r8
    imul rax, r12   # i * n
    lea r10, [r14 + rax*8]  # r10 = &C[i, 0]
    
    xor r11, r11    # j = 0
    
.L_col_loop:
    cmp r11, r8     # if j > i (but we want j <= i)
    ja .L_next_row
    
    # Compute address of A[j, :] = A + j*m*8
    mov rax, r11
    imul rax, r13   # j * m
    lea rsi, [r15 + rax*8]  # rsi = &A[j, 0]
    
    # dot product of A[i,:] and A[j,:]
    # dims: m
    vxorpd ymm4, ymm4, ymm4  # acc0
    vxorpd ymm5, ymm5, ymm5  # acc1
    
    xor edx, edx    # k = 0
    
.L_dot_loop:
    cmp edx, r13
    jge .L_dot_done
    
    # Load A[i, k] and A[j, k]
    mov rax, edx
    imul rax, r13
    add rax, r8
    vmovsd xmm2, [r15 + rax*8]
    
    mov rax, edx
    imul rax, r13
    add rax, r11
    vmovsd xmm3, [r15 + rax*8]
    
    vmovsd xmm6, [r9 + rdx*8]
    vmovsd xmm7, [rsi + rdx*8]
    vmulsd xmm2, xmm6, xmm7
    vaddsd xmm4, xmm4, xmm2
    
    inc edx
    jmp .L_dot_loop
    
.L_dot_done:
    # Load C[i, j]
    mov rax, r11
    imul rax, r12
    add rax, r8
    lea rdx, [r14 + rax*8]
    vmovsd xmm3, [rdx]
    
    # C[i,j] = alpha * dot + beta * C[i,j]
    vmulsd xmm3, xmm3, xmm1
    vmulsd xmm2, xmm4, xmm0
    vaddsd xmm3, xmm3, xmm2
    vmovsd [rdx], xmm3
    
    inc r11
    jmp .L_col_loop
    
.L_next_row:
    inc r8
    jmp .L_row_loop
    
.L_done:
    add rsp, 8
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
