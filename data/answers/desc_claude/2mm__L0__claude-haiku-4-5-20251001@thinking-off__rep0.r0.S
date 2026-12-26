.globl mm2

mm2:
    # Arguments (System V AMD64 ABI):
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # rcx = nl
    # xmm0 = alpha
    # xmm1 = beta
    # r8 = tmp
    # r9 = A
    # r10 (from stack+8) = B
    # r11 (from stack+16) = C
    # r12 (from stack+24) = D (using preserved register)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %r10, %r10              # B is already in r10
    mov 8(%rsp), %r10           # Load B from stack
    mov 16(%rsp), %r11          # Load C from stack
    mov 24(%rsp), %r12          # Load D from stack
    
    # Save alpha and beta
    movsd %xmm0, -8(%rbp)       # alpha on stack
    movsd %xmm1, -16(%rbp)      # beta on stack
    
    # First loop: compute tmp = alpha * A * B
    xor %r13, %r13              # i = 0
    
loop_i1:
    cmp %rdi, %r13
    jge end_loop_i1
    
    xor %r14, %r14              # j = 0
    
loop_j1:
    cmp %rsi, %r14
    jge end_loop_j1
    
    # tmp[i * nj + j] = 0.0
    xorpd %xmm2, %xmm2
    mov %r13, %rax
    imul %rsi, %rax
    add %r14, %rax
    movsd %xmm2, (%r8, %rax, 8)
    
    # Inner loop: k = 0 to nk-1
    xor %r15, %r15              # k = 0
    
loop_k1:
    cmp %rdx, %r15
    jge end_loop_k1
    
    # Load alpha
    movsd -8(%rbp), %xmm0
    
    # Load A[i * nk + k]
    mov %r13, %rax
    imul %rdx, %rax
    add %r15, %rax
    movsd (%r9, %rax, 8), %xmm3
    
    # Load B[k * nj + j]
    mov %r15, %rax
    imul %rsi, %rax
    add %r14, %rax
    movsd (%r10, %rax, 8), %xmm4
    
    # tmp[i*nj+j] += alpha * A[i*nk+k] * B[k*nj+j]
    movsd (%r8, %rax, 8), %xmm2
    mulsd %xmm3, %xmm4
    mulsd %xmm0, %xmm4
    addsd %xmm4, %xmm2
    
    mov %r13, %rax
    imul %rsi, %rax
    add %r14, %rax
    movsd %xmm2, (%r8, %rax, 8)
    
    inc %r15
    jmp loop_k1
    
end_loop_k1:
    inc %r14
    jmp loop_j1
    
end_loop_j1:
    inc %r13
    jmp loop_i1
    
end_loop_i1:
    
    # Second loop: update D
    xor %r13, %r13              # i = 0
    
loop_i2:
    cmp %rdi, %r13
    jge end_loop_i2
    
    xor %r14, %r14              # j = 0
    
loop_j2:
    cmp %rcx, %r14
    jge end_loop_j2
    
    # D[i * nl + j] *= beta
    mov %r13, %rax
    imul %rcx, %rax
    add %r14, %rax
    movsd (%r12, %rax, 8), %xmm2
    movsd -16(%rbp), %xmm1
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%r12, %rax, 8)
    
    # Inner loop: k = 0 to nj-1
    xor %r15, %r15              # k = 0
    
loop_k2:
    cmp %rsi, %r15
    jge end_loop_k2
    
    # Load tmp[i * nj + k]
    mov %r13, %rax
    imul %rsi, %rax
    add %r15, %rax
    movsd (%r8, %rax, 8), %xmm3
    
    # Load C[k * nl + j]
    mov %r15, %rax
    imul %rcx, %rax
    add %r14, %rax
    movsd (%r11, %rax, 8), %xmm4
    
    # D[i*nl+j] += tmp[i*nj+k] * C[k*nl+j]
    mov %r13, %rax
    imul %rcx, %rax
    add %r14, %rax
    movsd (%r12, %rax, 8), %xmm2
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    movsd %xmm2, (%r12, %rax, 8)
    
    inc %r15
    jmp loop_k2
    
end_loop_k2:
    inc %r14
    jmp loop_j2
    
end_loop_j2:
    inc %r13
    jmp loop_i2
    
end_loop_i2:
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
