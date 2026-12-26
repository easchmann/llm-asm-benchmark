.globl gemm

gemm:
    # Arguments (System V AMD64 ABI):
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # xmm0 = alpha
    # xmm1 = beta
    # rcx = C
    # r8 = A
    # r9 = B
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    
    # Register allocation:
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # xmm0 = alpha
    # xmm1 = beta
    # rcx = C
    # r8 = A
    # r9 = B
    # r12 = current i
    # r13 = current j
    # r14 = current k
    # rax, rbx = temporary
    
    xorq %r12, %r12        # i = 0
    
    # Main loop over i
.L_i_loop:
    cmpq %rdi, %r12
    jge .L_i_end
    
    # Beta multiplication phase: multiply C[i * nj + j] by beta for all j
    xorq %r13, %r13        # j = 0
    
.L_beta_loop:
    cmpq %rsi, %r13
    jge .L_beta_end
    
    # Calculate index: i * nj + j
    movq %r12, %rax
    imulq %rsi, %rax
    addq %r13, %rax
    
    # C[i * nj + j] *= beta
    movsd (%rcx,%rax,8), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%rcx,%rax,8)
    
    incq %r13
    jmp .L_beta_loop
    
.L_beta_end:
    
    # K loop: accumulate products
    xorq %r14, %r14        # k = 0
    
.L_k_loop:
    cmpq %rdx, %r14
    jge .L_k_end
    
    # Load A[i * nk + k]
    movq %r12, %rax
    imulq %rdx, %rax
    addq %r14, %rax
    movsd (%r8,%rax,8), %xmm2
    
    # Multiply by alpha
    mulsd %xmm0, %xmm2    # xmm2 = alpha * A[i * nk + k]
    
    # J loop
    xorq %r13, %r13        # j = 0
    
.L_j_loop:
    cmpq %rsi, %r13
    jge .L_j_end
    
    # Load B[k * nj + j]
    movq %r14, %rax
    imulq %rsi, %rax
    addq %r13, %rax
    movsd (%r9,%rax,8), %xmm3
    
    # Multiply: alpha * A[i * nk + k] * B[k * nj + j]
    movsd %xmm2, %xmm4
    mulsd %xmm3, %xmm4
    
    # Load and accumulate into C[i * nj + j]
    movq %r12, %rax
    imulq %rsi, %rax
    addq %r13, %rax
    movsd (%rcx,%rax,8), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%rcx,%rax,8)
    
    incq %r13
    jmp .L_j_loop
    
.L_j_end:
    incq %r14
    jmp .L_k_loop
    
.L_k_end:
    incq %r12
    jmp .L_i_loop
    
.L_i_end:
    # Restore and return
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq
