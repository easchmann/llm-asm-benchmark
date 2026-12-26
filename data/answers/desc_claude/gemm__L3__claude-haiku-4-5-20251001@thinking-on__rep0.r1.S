.globl gemm

gemm:
    pushq %r12
    pushq %r13
    pushq %r14
    
    movq %rsi, %r13            # r13 = nj
    movq %rdx, %r14            # r14 = nk
    
    xorq %r10, %r10            # i = 0
.L_i_loop:
    cmpq %rdi, %r10
    jge .L_i_end
    
    xorq %r11, %r11            # j = 0
.L_j_loop:
    cmpq %r13, %r11
    jge .L_j_end
    
    # Compute index in C: i * nj + j
    movq %r10, %rax
    imulq %r13, %rax
    addq %r11, %rax
    
    # Load C[i,j] and multiply by beta
    movsd (%rcx,%rax,8), %xmm3
    mulsd %xmm1, %xmm3
    
    xorq %r12, %r12            # k = 0
.L_k_loop:
    cmpq %r14, %r12
    jge .L_k_end
    
    # Load A[i,k]
    movq %r10, %rax
    imulq %r14, %rax
    addq %r12, %rax
    movsd (%r8,%rax,8), %xmm4
    
    # Load B[k,j]
    movq %r12, %rax
    imulq %r13, %rax
    addq %r11, %rax
    movsd (%r9,%rax,8), %xmm5
    
    # Compute alpha * A[i,k] * B[k,j]
    mulsd %xmm5, %xmm4
    mulsd %xmm0, %xmm4
    
    # Accumulate into C[i,j]
    addsd %xmm4, %xmm3
    
    incq %r12
    jmp .L_k_loop
    
.L_k_end:
    # Store result C[i,j]
    movq %r10, %rax
    imulq %r13, %rax
    addq %r11, %rax
    movsd %xmm3, (%rcx,%rax,8)
    
    incq %r11
    jmp .L_j_loop
    
.L_j_end:
    incq %r10
    jmp .L_i_loop
    
.L_i_end:
    popq %r14
    popq %r13
    popq %r12
    ret
