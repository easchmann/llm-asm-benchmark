.globl bicg
bicg:
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    
    movq 16(%rbp), %r10  # r is the 7th argument on stack
    
    # Compute s = A^T * r
    xorq %rax, %rax     # j = 0
    
.loop_s_j:
    cmpq %rdi, %rax     # j < m?
    jge .s_done
    
    pxor %xmm0, %xmm0   # s[j] = 0.0
    
    xorq %r11, %r11     # i = 0
    
.loop_s_i:
    cmpq %rsi, %r11     # i < n?
    jge .s_j_done
    
    # Calculate offset for A[i*m + j]
    movq %r11, %r12
    imulq %rdi, %r12    # r12 = i*m
    addq %rax, %r12     # r12 = i*m + j
    shlq $3, %r12       # r12 = (i*m + j)*8
    
    movsd (%rdx,%r12), %xmm1   # xmm1 = A[i*m + j]
    movsd (%r10,%r11,8), %xmm2 # xmm2 = r[i]
    
    mulsd %xmm2, %xmm1  # xmm1 = A[i*m + j] * r[i]
    addsd %xmm1, %xmm0  # xmm0 += xmm1
    
    incq %r11
    jmp .loop_s_i
    
.s_j_done:
    movsd %xmm0, (%rcx,%rax,8)  # s[j] = xmm0
    incq %rax
    jmp .loop_s_j
    
.s_done:
    # Compute q = A * p
    xorq %r11, %r11     # i = 0
    
.loop_q_i:
    cmpq %rsi, %r11     # i < n?
    jge .q_done
    
    pxor %xmm0, %xmm0   # q[i] = 0.0
    
    xorq %rax, %rax     # j = 0
    
.loop_q_j:
    cmpq %rdi, %rax     # j < m?
    jge .q_i_done
    
    # Calculate offset for A[i*m + j]
    movq %r11, %r12
    imulq %rdi, %r12    # r12 = i*m
    addq %rax, %r12     # r12 = i*m + j
    shlq $3, %r12       # r12 = (i*m + j)*8
    
    movsd (%rdx,%r12), %xmm1   # xmm1 = A[i*m + j]
    movsd (%r9,%rax,8), %xmm2  # xmm2 = p[j]
    
    mulsd %xmm2, %xmm1  # xmm1 = A[i*m + j] * p[j]
    addsd %xmm1, %xmm0  # xmm0 += xmm1
    
    incq %rax
    jmp .loop_q_j
    
.q_i_done:
    movsd %xmm0, (%r8,%r11,8)   # q[i] = xmm0
    
    incq %r11
    jmp .loop_q_i
    
.q_done:
    popq %r12
    popq %rbp
    retq
