.globl mm2
mm2:
    push %rbx
    push %r12
    
    # Stack layout after pushes:
    # 0(%rsp) = %r12
    # 8(%rsp) = %rbx
    # 16(%rsp) = return address
    # 24(%rsp) = tmp
    # 32(%rsp) = A
    # 40(%rsp) = B
    # 48(%rsp) = C
    # 56(%rsp) = D
    
    mov 24(%rsp), %r12  # r12 = tmp
    mov 32(%rsp), %r8   # r8 = A
    mov 40(%rsp), %r9   # r9 = B
    mov 48(%rsp), %r10  # r10 = C
    mov 56(%rsp), %r11  # r11 = D
    
    movsd %xmm0, %xmm8  # xmm8 = alpha
    movsd %xmm1, %xmm9  # xmm9 = beta
    
    # First loop: tmp = alpha * (A * B)
    xor %rax, %rax      # i = 0
    
.L_i1:
    cmp %rax, %rdi
    jge .L_i1_end
    
    xor %rbx, %rbx      # j = 0
    
.L_j1:
    cmp %rbx, %rsi
    jge .L_j1_end
    
    pxor %xmm0, %xmm0   # sum = 0.0
    
    xor %r14, %r14      # k = 0
    
.L_k1:
    cmp %r14, %rdx
    jge .L_k1_end
    
    # Load A[i*nk + k]
    mov %rax, %r13
    imul %rdx, %r13
    add %r14, %r13
    shl $3, %r13
    movsd (%r8, %r13), %xmm1
    
    # Load B[k*nj + j]
    mov %r14, %r13
    imul %rsi, %r13
    add %rbx, %r13
    shl $3, %r13
    movsd (%r9, %r13), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r14
    jmp .L_k1
    
.L_k1_end:
    # Scale by alpha and store in tmp[i*nj + j]
    mulsd %xmm8, %xmm0
    
    mov %rax, %r13
    imul %rsi, %r13
    add %rbx, %r13
    shl $3, %r13
    movsd %xmm0, (%r12, %r13)
    
    inc %rbx
    jmp .L_j1
    
.L_j1_end:
    inc %rax
    jmp .L_i1
    
.L_i1_end:
    
    # Second loop: D = beta * D + tmp * C
    xor %rax, %rax      # i = 0
    
.L_i2:
    cmp %rax, %rdi
    jge .L_i2_end
    
    xor %r14, %r14      # l = 0
    
.L_l2:
    cmp %r14, %rcx
    jge .L_l2_end
    
    # Load D[i*nl + l] and scale by beta
    mov %rax, %r13
    imul %rcx, %r13
    add %r14, %r13
    shl $3, %r13
    movsd (%r11, %r13), %xmm0
    mulsd %xmm9, %xmm0
    
    pxor %xmm1, %xmm1   # sum = 0.0
    
    xor %rbx, %rbx      # j = 0
    
.L_j2:
    cmp %rbx, %rsi
    jge .L_j2_end
    
    # Load tmp[i*nj + j]
    mov %rax, %r13
    imul %rsi, %r13
    add %rbx, %r13
    shl $3, %r13
    movsd (%r12, %r13), %xmm2
    
    # Load C[j*nl + l]
    mov %rbx, %r13
    imul %rcx, %r13
    add %r14, %r13
    shl $3, %r13
    movsd (%r10, %r13), %xmm3
    
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %rbx
    jmp .L_j2
    
.L_j2_end:
    # D[i*nl + l] = beta * D[i*nl + l] + sum
    addsd %xmm1, %xmm0
    
    mov %rax, %r13
    imul %rcx, %r13
    add %r14, %r13
    shl $3, %r13
    movsd %xmm0, (%r11, %r13)
    
    inc %r14
    jmp .L_l2
    
.L_l2_end:
    inc %rax
    jmp .L_i2
    
.L_i2_end:
    
    pop %r12
    pop %rbx
    ret
