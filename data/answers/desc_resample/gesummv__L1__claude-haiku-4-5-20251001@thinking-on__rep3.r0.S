.globl gesummv
gesummv:
    # rdi: n
    # xmm0: alpha
    # xmm1: beta
    # rsi: A
    # rdx: B
    # rcx: tmp
    # r8: x
    # r9: y
    
    # For each row i:
    xor %r10, %r10      # i = 0
    
row_loop:
    cmp %r10, %rdi      # if i >= n, exit loop
    jge row_loop_end
    
    # Compute tmp[i] = sum of A[i][j] * x[j]
    xorpd %xmm4, %xmm4  # tmp[i] = 0.0
    
    # Compute y[i] = sum of B[i][j] * x[j]
    xorpd %xmm5, %xmm5  # y[i] = 0.0
    
    xor %r11, %r11      # j = 0
    
compute_loop:
    cmp %r11, %rdi      # if j >= n, exit loop
    jge compute_end
    
    # Calculate index: i*n + j
    mov %r10, %rax
    imul %rdi, %rax     # rax = i * n
    add %r11, %rax      # rax = i*n + j
    
    movsd (%rsi,%rax,8), %xmm6  # Load A[i][j]
    movsd (%rdx,%rax,8), %xmm7  # Load B[i][j]
    movsd (%r8,%r11,8), %xmm8   # Load x[j]
    
    # tmp[i] += A[i][j] * x[j]
    mulsd %xmm8, %xmm6
    addsd %xmm6, %xmm4
    
    # y[i] += B[i][j] * x[j]
    mulsd %xmm8, %xmm7
    addsd %xmm7, %xmm5
    
    inc %r11
    jmp compute_loop
    
compute_end:
    # y[i] = alpha * tmp[i] + beta * y[i]
    
    # Compute alpha * tmp[i]
    movsd %xmm4, %xmm6
    mulsd %xmm0, %xmm6
    
    # Compute beta * y[i]
    mulsd %xmm1, %xmm5
    
    # y[i] = alpha * tmp[i] + beta * y[i]
    addsd %xmm6, %xmm5
    
    # Store tmp[i] and y[i]
    movsd %xmm4, (%rcx,%r10,8)
    movsd %xmm5, (%r9,%r10,8)
    
    inc %r10
    jmp row_loop
    
row_loop_end:
    ret
