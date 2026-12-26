.globl mm2
mm2:
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A
    # Stack: 16(%rbp) = B, 24(%rbp) = C, 32(%rbp) = D
    
    movq 16(%rbp), %r10   # r10 = B
    movq 24(%rbp), %r11   # r11 = C
    movq 32(%rbp), %r12   # r12 = D
    
    # ======== First Loop: tmp = alpha * A * B ========
    xorq %r13, %r13        # i = 0
.L1_i:
    cmpq %rdi, %r13
    jge .L1_i_end
    
    xorq %r14, %r14        # j = 0
.L1_j:
    cmpq %rsi, %r14
    jge .L1_j_end
    
    pxor %xmm2, %xmm2     # accumulator = 0.0
    xorq %r15, %r15        # k = 0
.L1_k:
    cmpq %rdx, %r15
    jge .L1_k_end
    
    # Load A[i*nk + k]
    movq %r13, %rax
    imulq %rdx, %rax
    addq %r15, %rax
    movsd (%r9,%rax,8), %xmm3
    
    # Load B[k*nj + j]
    movq %r15, %rax
    imulq %rsi, %rax
    addq %r14, %rax
    movsd (%r10,%rax,8), %xmm4
    
    # accumulator += alpha * A[i*nk+k] * B[k*nj+j]
    mulsd %xmm0, %xmm3
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    incq %r15
    jmp .L1_k
.L1_k_end:
    
    # Store tmp[i*nj + j]
    movq %r13, %rax
    imulq %rsi, %rax
    addq %r14, %rax
    movsd %xmm2, (%r8,%rax,8)
    
    incq %r14
    jmp .L1_j
.L1_j_end:
    incq %r13
    jmp .L1_i
.L1_i_end:
    
    # ======== Second Loop: D = beta*D + tmp*C ========
    xorq %r13, %r13        # i = 0
.L2_i:
    cmpq %rdi, %r13
    jge .L2_i_end
    
    xorq %r14, %r14        # j = 0
.L2_j:
    cmpq %rcx, %r14
    jge .L2_j_end
    
    # Calculate D[i*nl + j] address
    movq %r13, %rax
    imulq %rcx, %rax
    addq %r14, %rax
    
    # D[i*nl + j] *= beta
    movsd (%r12,%rax,8), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%r12,%rax,8)
    
    xorq %r15, %r15        # k = 0
.L2_k:
    cmpq %rsi, %r15
    jge .L2_k_end
    
    # Load tmp[i*nj + k]
    movq %r13, %rax
    imulq %rsi, %rax
    addq %r15, %rax
    movsd (%r8,%rax,8), %xmm3
    
    # Load C[k*nl + j]
    movq %r15, %rax
    imulq %rcx, %rax
    addq %r14, %rax
    movsd (%r11,%rax,8), %xmm4
    
    # Multiply and add to D[i*nl+j]
    mulsd %xmm4, %xmm3
    
    movq %r13, %rax
    imulq %rcx, %rax
    addq %r14, %rax
    movsd (%r12,%rax,8), %xmm2
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r12,%rax,8)
    
    incq %r15
    jmp .L2_k
.L2_k_end:
    incq %r14
    jmp .L2_j
.L2_j_end:
    incq %r13
    jmp .L2_i
.L2_i_end:
    
    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    retq
