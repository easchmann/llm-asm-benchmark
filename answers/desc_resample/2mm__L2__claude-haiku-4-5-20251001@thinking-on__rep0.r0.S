.text
.globl mm2

mm2:
    push %rbp
    mov %rsp, %rbp
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments:
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # rcx = nl
    # xmm0 = alpha
    # xmm1 = beta
    # 16(%rbp) = tmp
    # 24(%rbp) = A
    # 32(%rbp) = B
    # 40(%rbp) = C
    # 48(%rbp) = D
    
    # Move arguments to callee-saved registers
    mov %rdi, %r13         # ni
    mov %rsi, %r14         # nj
    mov %rdx, %r15         # nk
    mov %rcx, %r11         # nl
    
    mov 16(%rbp), %r8      # tmp
    mov 24(%rbp), %r9      # A
    mov 32(%rbp), %r10     # B
    mov 40(%rbp), %r12     # C
    mov 48(%rbp), %rbx     # D
    
    # Save alpha and beta on stack
    sub $16, %rsp
    movsd %xmm0, 0(%rsp)   # alpha
    movsd %xmm1, 8(%rsp)   # beta
    
    # First loop: compute tmp = alpha * A * B
    xor %rcx, %rcx         # i = 0
    
.L_loop_i_ab:
    cmp %r13, %rcx
    jge .L_end_ab
    
    xor %rdx, %rdx         # j = 0
    
.L_loop_j_ab:
    cmp %r14, %rdx
    jge .L_next_i_ab
    
    xorpd %xmm2, %xmm2     # sum = 0
    
    xor %rax, %rax         # k = 0
    
.L_loop_k_ab:
    cmp %r15, %rax
    jge .L_store_ab
    
    # A[i*nk + k]
    mov %rcx, %rsi
    imul %r15, %rsi
    add %rax, %rsi
    movsd (%r9, %rsi, 8), %xmm3
    
    # B[k*nj + j]
    mov %rax, %rsi
    imul %r14, %rsi
    add %rdx, %rsi
    movsd (%r10, %rsi, 8), %xmm4
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %rax
    jmp .L_loop_k_ab
    
.L_store_ab:
    # tmp[i*nj + j] = alpha * sum
    movsd 0(%rsp), %xmm3   # alpha
    mulsd %xmm3, %xmm2
    
    mov %rcx, %rsi
    imul %r14, %rsi
    add %rdx, %rsi
    movsd %xmm2, (%r8, %rsi, 8)
    
    inc %rdx
    jmp .L_loop_j_ab
    
.L_next_i_ab:
    inc %rcx
    jmp .L_loop_i_ab
    
.L_end_ab:
    # Second loop: compute D = tmp * C + beta * D
    
    xor %rcx, %rcx         # i = 0
    
.L_loop_i_d:
    cmp %r13, %rcx
    jge .L_end_d
    
    xor %rdx, %rdx         # l = 0
    
.L_loop_l_d:
    cmp %r11, %rdx
    jge .L_next_i_d
    
    xorpd %xmm2, %xmm2     # sum = 0
    
    xor %rax, %rax         # j = 0
    
.L_loop_j_d:
    cmp %r14, %rax
    jge .L_update_d
    
    # tmp[i*nj + j]
    mov %rcx, %rsi
    imul %r14, %rsi
    add %rax, %rsi
    movsd (%r8, %rsi, 8), %xmm3
    
    # C[j*nl + l]
    mov %rax, %rsi
    imul %r11, %rsi
    add %rdx, %rsi
    movsd (%r12, %rsi, 8), %xmm4
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %rax
    jmp .L_loop_j_d
    
.L_update_d:
    # D[i*nl + l] = sum + beta * D[i*nl + l]
    mov %rcx, %rsi
    imul %r11, %rsi
    add %rdx, %rsi
    
    movsd (%rbx, %rsi, 8), %xmm3
    movsd 8(%rsp), %xmm4   # beta
    mulsd %xmm4, %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%rbx, %rsi, 8)
    
    inc %rdx
    jmp .L_loop_l_d
    
.L_next_i_d:
    inc %rcx
    jmp .L_loop_i_d
    
.L_end_d:
    # Restore and return
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
