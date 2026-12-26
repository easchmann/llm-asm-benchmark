.globl gesummv
.type gesummv, @function
gesummv:
    # Arguments (System V AMD64 calling convention):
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
    push %r14
    push %r15
    
    # Move arguments to callee-saved registers for safe storage
    mov %rdi, %r12   # r12 = n
    mov %rsi, %r13   # r13 = A
    mov %rdx, %r14   # r14 = B
    mov %rcx, %r15   # r15 = tmp
    # r8 = x, r9 = y (kept in their registers)
    
    xor %rbx, %rbx   # rbx = i = 0
    
    # Outer loop: for each row i
.loop_i:
    cmp %r12, %rbx
    jge .done
    
    # Calculate base index for row i: i * n
    mov %rbx, %rcx
    imul %r12, %rcx
    
    # Initialize accumulators for this row
    xorpd %xmm2, %xmm2  # sum_A = 0.0 (accumulator for A*x)
    xorpd %xmm3, %xmm3  # sum_B = 0.0 (accumulator for B*x)
    
    xor %r10, %r10   # r10 = j = 0
    
    # Inner loop: for each column j
.loop_j:
    cmp %r12, %r10
    jge .end_j
    
    # Calculate element index: i*n + j
    mov %rcx, %r11
    add %r10, %r11
    
    # Load A[i*n+j], B[i*n+j], and x[j]
    movsd (%r13, %r11, 8), %xmm4  # xmm4 = A[i*n+j]
    movsd (%r14, %r11, 8), %xmm5  # xmm5 = B[i*n+j]
    movsd (%r8, %r10, 8), %xmm6   # xmm6 = x[j]
    
    # Accumulate tmp[i] += A[i*n+j] * x[j]
    movsd %xmm4, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm2
    
    # Accumulate y[i] += B[i*n+j] * x[j]
    movsd %xmm5, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm3
    
    inc %r10
    jmp .loop_j
    
.end_j:
    # Compute y[i] = alpha * tmp[i] + beta * y[i]
    movsd %xmm0, %xmm4
    mulsd %xmm2, %xmm4  # xmm4 = alpha * sum_A
    
    movsd %xmm1, %xmm5
    mulsd %xmm3, %xmm5  # xmm5 = beta * sum_B
    
    addsd %xmm5, %xmm4  # xmm4 = alpha*sum_A + beta*sum_B
    
    # Store results
    movsd %xmm2, (%r15, %rbx, 8)  # tmp[i] = sum_A
    movsd %xmm4, (%r9, %rbx, 8)   # y[i] = result
    
    inc %rbx
    jmp .loop_i
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
