.globl mm2
mm2:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Arguments (System V AMD64 ABI):
    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %rcx = nl
    # %xmm0 = alpha
    # %xmm1 = beta
    # %r8 = tmp
    # %r9 = A
    # 16(%rbp) = B
    # 24(%rbp) = C
    # 32(%rbp) = D
    
    # Save arguments to callee-saved registers
    movq %r8, %r12      # r12 = tmp
    movq %r9, %r13      # r13 = A
    movq 16(%rbp), %r14 # r14 = B
    movq 24(%rbp), %r15 # r15 = C
    movq 32(%rbp), %r11 # r11 = D
    
    # First loop: tmp = alpha * A * B
    xorq %r10, %r10     # i = 0
.L1_i:
    cmpq %rdi, %r10
    jge .L1_i_end
    
    xorq %rax, %rax     # j = 0
.L1_j:
    cmpq %rsi, %rax
    jge .L1_j_end
    
    # Initialize tmp[i*nj+j] to 0
    pxor %xmm2, %xmm2
    
    xorq %r8, %r8       # k = 0
.L1_k:
    cmpq %rdx, %r8
    jge .L1_k_end
    
    # Load A[i*nk+k]
    movq %r10, %r9
    imulq %rdx, %r9
    addq %r8, %r9
    movsd (%r13, %r9, 8), %xmm3
    
    # Load B[k*nj+j]
    movq %r8, %r9
    imulq %rsi, %r9
    addq %rax, %r9
    movsd (%r14, %r9, 8), %xmm4
    
    # tmp[i*nj+j] += alpha * A[i*nk+k] * B[k*nj+j]
    mulsd %xmm0, %xmm3
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    incq %r8
    jmp .L1_k
    
.L1_k_end:
    # Store tmp[i*nj+j]
    movq %r10, %r9
    imulq %rsi, %r9
    addq %rax, %r9
    movsd %xmm2, (%r12, %r9, 8)
    
    incq %rax
    jmp .L1_j
    
.L1_j_end:
    incq %r10
    jmp .L1_i
    
.L1_i_end:
    
    # Second loop: D = D * beta + tmp * C
    xorq %r10, %r10     # i = 0
.L2_i:
    cmpq %rdi, %r10
    jge .L2_i_end
    
    xorq %rax, %rax     # j = 0
.L2_j:
    cmpq %rcx, %rax
    jge .L2_j_end
    
    # D[i*nl+j] *= beta
    movq %r10, %r9
    imulq %rcx, %r9
    addq %rax, %r9
    
    movsd (%r11, %r9, 8), %xmm2
    mulsd %xmm1, %xmm2
    
    # For loop: D[i*nl+j] += tmp[i*nj+k] * C[k*nl+j]
    xorq %r8, %r8       # k = 0
.L2_k:
    cmpq %rsi, %r8
    jge .L2_k_end
    
    # tmp[i*nj+k]
    movq %r10, %r9
    imulq %rsi, %r9
    addq %r8, %r9
    movsd (%r12, %r9, 8), %xmm3
    
    # C[k*nl+j]
    movq %r8, %r9
    imulq %rcx, %r9
    addq %rax, %r9
    movsd (%r15, %r9, 8), %xmm4
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    incq %r8
    jmp .L2_k
    
.L2_k_end:
    # Store D[i*nl+j]
    movq %r10, %r9
    imulq %rcx, %r9
    addq %rax, %r9
    movsd %xmm2, (%r11, %r9, 8)
    
    incq %rax
    jmp .L2_j
    
.L2_j_end:
    incq %r10
    jmp .L2_i
    
.L2_i_end:
    
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
