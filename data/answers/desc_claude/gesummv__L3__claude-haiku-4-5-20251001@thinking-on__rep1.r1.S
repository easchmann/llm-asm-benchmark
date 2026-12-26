.text
.globl gesummv
.type gesummv, @function
gesummv:
    # Parameters (System V AMD64 ABI):
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A (pointer)
    # rdx = B (pointer)
    # rcx = tmp (pointer)
    # r8 = x (pointer)
    # r9 = y (pointer)
    
    pushq %r12
    
    testq %rdi, %rdi
    jle .end
    
    xorq %r10, %r10      # i = 0
    
.loop_i:
    cmpq %rdi, %r10
    jge .end
    
    xorpd %xmm2, %xmm2   # sum_a = 0.0
    xorpd %xmm3, %xmm3   # sum_b = 0.0
    
    xorq %r11, %r11      # j = 0
    
.loop_j:
    cmpq %rdi, %r11
    jge .end_j
    
    # Compute index = i*n + j
    movq %r10, %r12
    imulq %rdi, %r12
    addq %r11, %r12
    
    # Load x[j]
    movsd (%r8, %r11, 8), %xmm4
    
    # Load A[i*n + j] and B[i*n + j]
    movsd (%rsi, %r12, 8), %xmm5
    movsd (%rdx, %r12, 8), %xmm6
    
    # Multiply by x[j] and accumulate
    mulsd %xmm4, %xmm5   # A[i*n + j] * x[j]
    mulsd %xmm4, %xmm6   # B[i*n + j] * x[j]
    addsd %xmm5, %xmm2   # sum_a += A[i*n + j] * x[j]
    addsd %xmm6, %xmm3   # sum_b += B[i*n + j] * x[j]
    
    incq %r11
    jmp .loop_j
    
.end_j:
    # Scale by alpha and beta
    mulsd %xmm0, %xmm2   # sum_a *= alpha
    mulsd %xmm1, %xmm3   # sum_b *= beta
    addsd %xmm3, %xmm2   # sum_a += sum_b
    
    # Store result in y[i]
    movsd %xmm2, (%r9, %r10, 8)
    
    incq %r10
    jmp .loop_i
    
.end:
    popq %r12
    ret
