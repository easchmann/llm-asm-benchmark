.globl gemver
gemver:
    push rbp
    mov rbp, rsp
    push r12
    push r13
    push r14
    push r15
    
    mov r10, [rbp+16]  # w
    mov r11, [rbp+24]  # x
    mov r12, [rbp+32]  # y
    mov r13, [rbp+40]  # z
    
    # Step 1: A += u1*v1^T + u2*v2^T
    xor rax, rax
.L1_i:
    cmp rax, rdi
    jge .L1_end
    
    mov r14, rax
    imul r14, rdi
    
    movsd xmm2, [rdx + rax*8]  # u1[i]
    movsd xmm3, [r8 + rax*8]   # u2[i]
    
    xor rbx, rbx
.L1_j:
    cmp rbx, rdi
    jge .L1_i_inc
    
    movsd xmm4, [rcx + rbx*8]  # v1[j]
    movsd xmm5, [r9 + rbx*8]   # v2[j]
    
    mov r15, r14
    add r15, rbx
    
    movsd xmm6, [rsi + r15*8]
    movsd xmm7, xmm2
    mulsd xmm7, xmm4
    addsd xmm6, xmm7
    movsd xmm7, xmm3
    mulsd xmm7, xmm5
    addsd xmm6, xmm7
    movsd [rsi + r15*8], xmm6
    
    add rbx, 1
    jmp .L1_j
.L1_i_inc:
    add rax, 1
    jmp .L1_i
.L1_end:
    
    # Step 2: x += beta*A^T*y + z
    xor rax, rax
.L2_i:
    cmp rax, rdi
    jge .L2_end
    
    pxor xmm2, xmm2
    xor rbx, rbx
.L2_j:
    cmp rbx, rdi
    jge .L2_i_inc
    
    mov r14, rbx
    imul r14, rdi
    add r14, rax
    
    movsd xmm3, [rsi + r14*8]
    movsd xmm4, [r12 + rbx*8]
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    add rbx, 1
    jmp .L2_j
.L2_i_inc:
    mulsd xmm2, xmm1
    addsd xmm2, [r13 + rax*8]
    addsd xmm2, [r11 + rax*8]
    movsd [r11 + rax*8], xmm2
    
    add rax, 1
    jmp .L2_i
.L2_end:
    
    # Step 3: w += alpha*A*x
    xor rax, rax
.L3_i:
    cmp rax, rdi
    jge .L3_end
    
    mov r14, rax
    imul r14, rdi
    
    pxor xmm2, xmm2
    xor rbx, rbx
.L3_j:
    cmp rbx, rdi
    jge .L3_i_inc
    
    mov r15, r14
    add r15, rbx
    
    movsd xmm3, [rsi + r15*8]
    movsd xmm4, [r11 + rbx*8]
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    add rbx, 1
    jmp .L3_j
.L3_i_inc:
    mulsd xmm2, xmm0
    addsd xmm2, [r10 + rax*8]
    movsd [r10 + rax*8], xmm2
    
    add rax, 1
    jmp .L3_i
.L3_end:
    
    pop r15
    pop r14
    pop r13
    pop r12
    leave
    ret
