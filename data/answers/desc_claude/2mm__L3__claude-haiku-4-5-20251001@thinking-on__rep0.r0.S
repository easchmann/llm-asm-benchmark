.globl mm2
mm2:
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Load stack arguments
    mov 40(%rsp), %r8   # tmp
    mov 48(%rsp), %r9   # A
    mov 56(%rsp), %r10  # B
    mov 64(%rsp), %r11  # C
    mov 72(%rsp), %r12  # D
    
    # Save alpha and beta
    movsd %xmm0, %xmm4
    movsd %xmm1, %xmm5
    
    # First loop: tmp = alpha * (A * B)
    xor %r13, %r13      # i = 0
    
loop_i:
    cmp %r13, %rdi
    jle end_loop_i
    
    xor %r14, %r14      # j = 0
    
loop_j:
    cmp %r14, %rsi
    jle end_loop_j
    
    pxor %xmm6, %xmm6   # sum = 0.0
    
    xor %r15, %r15      # k = 0
    
loop_k:
    cmp %r15, %rdx
    jle end_loop_k
    
    # Load A[i][k]
    mov %r13, %rax
    imul %rdx, %rax
    add %r15, %rax
    shl $3, %rax
    movsd (%r9, %rax), %xmm7
    
    # Load B[k][j]
    mov %r15, %rax
    imul %rsi, %rax
    add %r14, %rax
    shl $3, %rax
    movsd (%r10, %rax), %xmm8
    
    # Accumulate sum
    mulsd %xmm8, %xmm7
    addsd %xmm7, %xmm6
    
    inc %r15
    jmp loop_k
    
end_loop_k:
    # Scale sum by alpha and store in tmp[i][j]
    mulsd %xmm4, %xmm6
    
    mov %r13, %rax
    imul %rsi, %rax
    add %r14, %rax
    shl $3, %rax
    movsd %xmm6, (%r8, %rax)
    
    inc %r14
    jmp loop_j
    
end_loop_j:
    inc %r13
    jmp loop_i
    
end_loop_i:
    
    # Second loop: D = beta * D + tmp * C
    xor %r13, %r13      # i = 0
    
loop_i2:
    cmp %r13, %rdi
    jle end_loop_i2
    
    xor %r15, %r15      # l = 0
    
loop_l:
    cmp %r15, %rcx
    jle end_loop_l
    
    # Load and scale D[i][l]
    mov %r13, %rax
    imul %rcx, %rax
    add %r15, %rax
    shl $3, %rax
    movsd (%r12, %rax), %xmm6
    
    mulsd %xmm5, %xmm6
    
    # Compute sum(tmp[i][j] * C[j][l])
    pxor %xmm7, %xmm7   # sum = 0.0
    
    xor %r14, %r14      # j = 0
    
loop_j2:
    cmp %r14, %rsi
    jle end_loop_j2
    
    # Load tmp[i][j]
    mov %r13, %rax
    imul %rsi, %rax
    add %r14, %rax
    shl $3, %rax
    movsd (%r8, %rax), %xmm8
    
    # Load C[j][l]
    mov %r14, %rax
    imul %rcx, %rax
    add %r15, %rax
    shl $3, %rax
    movsd (%r11, %rax), %xmm9
    
    # Accumulate sum
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm7
    
    inc %r14
    jmp loop_j2
    
end_loop_j2:
    # D[i][l] = beta * D[i][l] + sum
    addsd %xmm7, %xmm6
    
    mov %r13, %rax
    imul %rcx, %rax
    add %r15, %rax
    shl $3, %rax
    movsd %xmm6, (%r12, %rax)
    
    inc %r15
    jmp loop_l
    
end_loop_l:
    inc %r13
    jmp loop_i2
    
end_loop_i2:
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret
