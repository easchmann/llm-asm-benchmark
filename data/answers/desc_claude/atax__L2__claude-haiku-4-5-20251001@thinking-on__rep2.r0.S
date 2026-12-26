.globl atax
atax:
    # rdi = m
    # rsi = n  
    # rdx = A (pointer)
    # rcx = x (pointer)
    # r8 = y (pointer)
    # r9 = tmp (pointer)
    
    # First: compute tmp = A * x
    # tmp[i] = sum(A[i][j] * x[j]) for j=0..n-1
    
    xorq %r10, %r10          # i = 0
.L1_loop_i:
    cmpq %rdi, %r10          
    jge .L1_end
    
    xorpd %xmm0, %xmm0       # xmm0 = 0.0
    
    xorq %r11, %r11          # j = 0
.L1_loop_j:
    cmpq %rsi, %r11          
    jge .L1_j_end
    
    movq %r10, %rax
    imulq %rsi, %rax         # rax = i * n
    addq %r11, %rax          # rax = i*n + j
    
    movsd (%rdx,%rax,8), %xmm1
    mulsd (%rcx,%r11,8), %xmm1
    addsd %xmm1, %xmm0
    
    incq %r11
    jmp .L1_loop_j
    
.L1_j_end:
    movsd %xmm0, (%r9,%r10,8)
    
    incq %r10
    jmp .L1_loop_i
    
.L1_end:
    # Second: compute y = A^T * tmp
    # y[j] = sum(A[i][j] * tmp[i]) for i=0..m-1
    
    xorq %r10, %r10          # j = 0
.L2_loop_j:
    cmpq %rsi, %r10          
    jge .L2_end
    
    xorpd %xmm0, %xmm0       # xmm0 = 0.0
    
    xorq %r11, %r11          # i = 0
.L2_loop_i:
    cmpq %rdi, %r11          
    jge .L2_i_end
    
    movq %r11, %rax
    imulq %rsi, %rax         # rax = i * n
    addq %r10, %rax          # rax = i*n + j
    
    movsd (%rdx,%rax,8), %xmm1
    mulsd (%r9,%r11,8), %xmm1
    addsd %xmm1, %xmm0
    
    incq %r11
    jmp .L2_loop_i
    
.L2_i_end:
    movsd %xmm0, (%r8,%r10,8)
    
    incq %r10
    jmp .L2_loop_j
    
.L2_end:
    ret
