.globl mm2
mm2:
    push %rbp
    mov %rsp, %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Load stack arguments
    mov 16(%rbp), %r10  # B
    mov 24(%rbp), %r11  # C
    mov 32(%rbp), %r12  # D
    
    # Register assignments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A, r10 = B, r11 = C, r12 = D
    # r13 = i, r14 = j, r15 = k (loop counters)
    
    # First loop: tmp = alpha * A * B
    xor %r13, %r13      # i = 0
loop_i1:
    cmp %rdi, %r13
    jge end_loop_i1
    
    xor %r14, %r14      # j = 0
loop_j1:
    cmp %rsi, %r14
    jge end_loop_j1
    
    # Calculate index: i * nj + j
    mov %r13, %rax
    imul %rsi, %rax
    add %r14, %rax
    
    # tmp[i*nj+j] = 0
    xorpd %xmm2, %xmm2
    movsd %xmm2, (%r8,%rax,8)
    
    # Inner loop k
    xor %r15, %r15      # k = 0
loop_k1:
    cmp %rdx, %r15
    jge end_loop_k1
    
    # Load A[i*nk+k]
    mov %r13, %rax
    imul %rdx, %rax
    add %r15, %rax
    movsd (%r9,%rax,8), %xmm3
    
    # Load B[k*nj+j]
    mov %r15, %rax
    imul %rsi, %rax
    add %r14, %rax
    movsd (%r10,%rax,8), %xmm4
    
    # Load tmp[i*nj+j]
    mov %r13, %rax
    imul %rsi, %rax
    add %r14, %rax
    movsd (%r8,%rax,8), %xmm5
    
    # tmp[i*nj+j] += alpha * A[i*nk+k] * B[k*nj+j]
    mulsd %xmm3, %xmm4
    mulsd %xmm0, %xmm4
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r8,%rax,8)
    
    inc %r15
    jmp loop_k1
end_loop_k1:
    
    inc %r14
    jmp loop_j1
end_loop_j1:
    
    inc %r13
    jmp loop_i1
end_loop_i1:
    
    # Second loop: D = beta * D + tmp * C
    xor %r13, %r13      # i = 0
loop_i2:
    cmp %rdi, %r13
    jge end_loop_i2
    
    xor %r14, %r14      # j = 0
loop_j2:
    cmp %rcx, %r14
    jge end_loop_j2
    
    # Calculate index: i * nl + j
    mov %r13, %rax
    imul %rcx, %rax
    add %r14, %rax
    
    # D[i*nl+j] *= beta
    movsd (%r12,%rax,8), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%r12,%rax,8)
    
    # Inner loop k
    xor %r15, %r15      # k = 0
loop_k2:
    cmp %rsi, %r15
    jge end_loop_k2
    
    # Load tmp[i*nj+k]
    mov %r13, %rax
    imul %rsi, %rax
    add %r15, %rax
    movsd (%r8,%rax,8), %xmm3
    
    # Load C[k*nl+j]
    mov %r15, %rax
    imul %rcx, %rax
    add %r14, %rax
    movsd (%r11,%rax,8), %xmm4
    
    # Load D[i*nl+j]
    mov %r13, %rax
    imul %rcx, %rax
    add %r14, %rax
    movsd (%r12,%rax,8), %xmm5
    
    # D[i*nl+j] += tmp[i*nj+k] * C[k*nl+j]
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r12,%rax,8)
    
    inc %r15
    jmp loop_k2
end_loop_k2:
    
    inc %r14
    jmp loop_j2
end_loop_j2:
    
    inc %r13
    jmp loop_i2
end_loop_i2:
    
    # Epilogue
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret
