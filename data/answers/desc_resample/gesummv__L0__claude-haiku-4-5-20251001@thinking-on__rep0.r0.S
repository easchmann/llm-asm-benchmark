.globl gesummv
gesummv:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8 = x
    # r9 = y
    
    push %rbx
    push %r12
    push %r13
    
    xor %rbx, %rbx      # i = 0
    
loop_i:
    cmp %rdi, %rbx      # Compute i - n
    jge end_loop_i      # Jump if i >= n
    
    # tmp[i] = 0.0
    pxor %xmm2, %xmm2   # xmm2 = 0.0
    movsd %xmm2, (%rcx, %rbx, 8)
    
    # y[i] = 0.0
    pxor %xmm3, %xmm3   # xmm3 = 0.0
    movsd %xmm3, (%r9, %rbx, 8)
    
    # Inner loop: j = 0 to n-1
    xor %r12, %r12      # j = 0
    
loop_j:
    cmp %rdi, %r12      # Compute j - n
    jge end_loop_j      # Jump if j >= n
    
    # Calculate index: i*n + j
    mov %rbx, %r13      # r13 = i
    imul %rdi, %r13     # r13 = i*n
    add %r12, %r13      # r13 = i*n + j
    
    # Load x[j]
    movsd (%r8, %r12, 8), %xmm5   # xmm5 = x[j]
    
    # tmp[i] += A[i*n + j] * x[j]
    movsd (%rsi, %r13, 8), %xmm4  # xmm4 = A[i*n + j]
    mulsd %xmm5, %xmm4            # xmm4 = A[i*n + j] * x[j]
    movsd (%rcx, %rbx, 8), %xmm6  # xmm6 = tmp[i]
    addsd %xmm4, %xmm6            # xmm6 = tmp[i] + A[i*n + j] * x[j]
    movsd %xmm6, (%rcx, %rbx, 8)  # tmp[i] = ...
    
    # y[i] += B[i*n + j] * x[j]
    movsd (%rdx, %r13, 8), %xmm7  # xmm7 = B[i*n + j]
    mulsd %xmm5, %xmm7            # xmm7 = B[i*n + j] * x[j]
    movsd (%r9, %rbx, 8), %xmm2   # xmm2 = y[i]
    addsd %xmm7, %xmm2            # xmm2 = y[i] + B[i*n + j] * x[j]
    movsd %xmm2, (%r9, %rbx, 8)   # y[i] = ...
    
    inc %r12
    jmp loop_j
    
end_loop_j:
    # y[i] = alpha * tmp[i] + beta * y[i]
    movsd (%rcx, %rbx, 8), %xmm2  # xmm2 = tmp[i]
    mulsd %xmm0, %xmm2            # xmm2 = alpha * tmp[i]
    movsd (%r9, %rbx, 8), %xmm3   # xmm3 = y[i]
    mulsd %xmm1, %xmm3            # xmm3 = beta * y[i]
    addsd %xmm3, %xmm2            # xmm2 = alpha * tmp[i] + beta * y[i]
    movsd %xmm2, (%r9, %rbx, 8)   # y[i] = ...
    
    inc %rbx
    jmp loop_i
    
end_loop_i:
    pop %r13
    pop %r12
    pop %rbx
    ret
