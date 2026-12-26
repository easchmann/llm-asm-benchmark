.globl mm2
mm2:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    
    movq 40(%rsp), %rbx  # B
    movq 48(%rsp), %r12  # C
    movq 56(%rsp), %r13  # D
    
    # First phase: compute tmp = alpha * A * B
    xorq %r10, %r10         # i = 0
.L_i_loop:
    cmpq %rdi, %r10         # if i >= ni
    jge .L_i_loop_end
    
    xorq %r11, %r11         # j = 0
.L_j_loop:
    cmpq %rsi, %r11         # if j >= nj
    jge .L_j_loop_end
    
    xorpd %xmm2, %xmm2    # sum = 0.0
    
    xorq %rax, %rax         # k = 0
.L_k_loop:
    cmpq %rdx, %rax         # if k >= nk
    jge .L_k_loop_end
    
    # Compute index for A[i*nk + k]
    movq %r10, %r14
    imulq %rdx, %r14
    addq %rax, %r14
    
    movsd (%r9, %r14, 8), %xmm3    # Load A[i*nk + k]
    
    # Compute index for B[k*nj + j]
    movq %rax, %r14
    imulq %rsi, %r14
    addq %r11, %r14
    
    movsd (%rbx, %r14, 8), %xmm4   # Load B[k*nj + j]
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    incq %rax
    jmp .L_k_loop
    
.L_k_loop_end:
    mulsd %xmm0, %xmm2    # Multiply by alpha
    
    # Compute index for tmp[i*nj + j]
    movq %r10, %r14
    imulq %rsi, %r14
    addq %r11, %r14
    
    movsd %xmm2, (%r8, %r14, 8)    # Store in tmp
    
    incq %r11
    jmp .L_j_loop
    
.L_j_loop_end:
    incq %r10
    jmp .L_i_loop
    
.L_i_loop_end:
    # Second phase: compute D = beta * D + tmp * C
    xorq %r10, %r10         # i = 0
.L_i2_loop:
    cmpq %rdi, %r10         # if i >= ni
    jge .L_i2_loop_end
    
    xorq %r11, %r11         # l = 0
.L_l_loop:
    cmpq %rcx, %r11         # if l >= nl
    jge .L_l_loop_end
    
    # Compute index for D[i*nl + l]
    movq %r10, %r14
    imulq %rcx, %r14
    addq %r11, %r14
    
    movsd (%r13, %r14, 8), %xmm2   # Load D[i*nl + l]
    mulsd %xmm1, %xmm2             # Multiply by beta
    
    xorq %rax, %rax         # j = 0
.L_j2_loop:
    cmpq %rsi, %rax         # if j >= nj
    jge .L_j2_loop_end
    
    # Compute index for tmp[i*nj + j]
    movq %r10, %r14
    imulq %rsi, %r14
    addq %rax, %r14
    
    movsd (%r8, %r14, 8), %xmm3    # Load tmp[i*nj + j]
    
    # Compute index for C[j*nl + l]
    movq %rax, %r14
    imulq %rcx, %r14
    addq %r11, %r14
    
    movsd (%r12, %r14, 8), %xmm4   # Load C[j*nl + l]
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    incq %rax
    jmp .L_j2_loop
    
.L_j2_loop_end:
    # Compute index for D[i*nl + l]
    movq %r10, %r14
    imulq %rcx, %r14
    addq %r11, %r14
    
    movsd %xmm2, (%r13, %r14, 8)   # Store in D
    
    incq %r11
    jmp .L_l_loop
    
.L_l_loop_end:
    incq %r10
    jmp .L_i2_loop
    
.L_i2_loop_end:
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
