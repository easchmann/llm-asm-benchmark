.globl bicg
bicg:
    # Arguments:
    # %rdi = m
    # %rsi = n
    # %rdx = A (pointer to matrix, row-major)
    # %rcx = s (pointer to output vector, size m)
    # %r8 = q (pointer to output vector, size n)
    # %r9 = p (pointer to input vector, size m)
    # 8(%rsp) = r (pointer to input vector, size n)
    
    pushq %r12      # Save callee-saved register
    
    movq 16(%rsp), %r10      # r10 = address of r (16 due to pushed r12)
    
    # Initialize s[i] = 0.0 for i = 0, 1, ..., m-1
    xorq %rax, %rax
.init_s_loop:
    cmpq %rdi, %rax
    jge .init_s_done
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rcx, %rax, 8)
    incq %rax
    jmp .init_s_loop
.init_s_done:
    
    # Main loop: for i = 0, 1, ..., n-1
    xorq %r11, %r11
.main_loop:
    cmpq %rsi, %r11
    jge .main_loop_done
    
    # Initialize q[i] = 0.0
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r8, %r11, 8)
    
    # Inner loop: for j = 0, 1, ..., m-1
    xorq %r12, %r12
.inner_loop:
    cmpq %rdi, %r12
    jge .inner_loop_done
    
    # Calculate offset: i*m + j
    movq %r11, %rax
    imulq %rdi, %rax
    addq %r12, %rax
    
    # Load operands
    movsd (%rdx, %rax, 8), %xmm1      # A[i*m + j]
    movsd (%r10, %r11, 8), %xmm2      # r[i]
    movsd (%r9, %r12, 8), %xmm3       # p[j]
    
    # s[j] += r[i] * A[i*m + j]
    movsd (%rcx, %r12, 8), %xmm4      # s[j]
    movsd %xmm1, %xmm5
    mulsd %xmm2, %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm4, (%rcx, %r12, 8)
    
    # q[i] += A[i*m + j] * p[j]
    movsd (%r8, %r11, 8), %xmm4       # q[i]
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm4
    movsd %xmm4, (%r8, %r11, 8)
    
    incq %r12
    jmp .inner_loop
    
.inner_loop_done:
    incq %r11
    jmp .main_loop
    
.main_loop_done:
    popq %r12       # Restore callee-saved register
    ret
