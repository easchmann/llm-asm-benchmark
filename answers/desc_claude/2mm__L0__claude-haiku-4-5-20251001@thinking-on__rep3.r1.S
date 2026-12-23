.globl mm2
.type mm2, @function
mm2:
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A
    # [rbp+16] = B, [rbp+24] = C, [rbp+32] = D
    
    movq 16(%rbp), %r10    # r10 = B
    movq 24(%rbp), %r11    # r11 = C
    movq 32(%rbp), %r12    # r12 = D
    
    # First loop: tmp = alpha * A * B
    xorq %r13, %r13        # i = 0
.L1_i_loop:
    cmpq %rdi, %r13        # i < ni ?
    jge .L1_i_end
    
    xorq %r14, %r14        # j = 0
.L1_j_loop:
    cmpq %rsi, %r14        # j < nj ?
    jge .L1_j_end
    
    pxor %xmm4, %xmm4      # accumulator = 0.0
    xorq %r15, %r15        # k = 0
    
.L1_k_loop:
    cmpq %rdx, %r15        # k < nk ?
    jge .L1_k_end
    
    # Load A[i*nk + k]
    movq %r13, %rax
    imulq %rdx, %rax       # rax = i * nk
    addq %r15, %rax        # rax = i * nk + k
    movsd (%r9,%rax,8), %xmm2
    
    # Load B[k*nj + j]
    movq %r15, %rax
    imulq %rsi, %rax       # rax = k * nj
    addq %r14, %rax        # rax = k * nj + j
    movsd (%r10,%rax,8), %xmm3
    
    # accumulator += alpha * A[i*nk + k] * B[k*nj + j]
    mulsd %xmm0, %xmm2
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm4
    
    incq %r15
    jmp .L1_k_loop
    
.L1_k_end:
    # Store tmp[i*nj + j]
    movq %r13, %rax
    imulq %rsi, %rax
    addq %r14, %rax
    movsd %xmm4, (%r8,%rax,8)
    
    incq %r14
    jmp .L1_j_loop
    
.L1_j_end:
    incq %r13
    jmp .L1_i_loop
    
.L1_i_end:
    
    # Second loop: D = beta * D + tmp * C
    xorq %r13, %r13        # i = 0
.L2_i_loop:
    cmpq %rdi, %r13        # i < ni ?
    jge .L2_i_end
    
    xorq %r14, %r14        # j = 0
.L2_j_loop:
    cmpq %rcx, %r14        # j < nl ?
    jge .L2_j_end
    
    # Load D[i*nl + j]
    movq %r13, %rax
    imulq %rcx, %rax
    addq %r14, %rax
    movsd (%r12,%rax,8), %xmm4
    
    # D[i*nl + j] *= beta
    mulsd %xmm1, %xmm4
    
    # Inner loop: accumulate tmp[i*nj + k] * C[k*nl + j]
    xorq %r15, %r15        # k = 0
    
.L2_k_loop:
    cmpq %rsi, %r15        # k < nj ?
    jge .L2_k_end
    
    # Load tmp[i*nj + k]
    movq %r13, %rax
    imulq %rsi, %rax
    addq %r15, %rax
    movsd (%r8,%rax,8), %xmm2
    
    # Load C[k*nl + j]
    movq %r15, %rax
    imulq %rcx, %rax
    addq %r14, %rax
    movsd (%r11,%rax,8), %xmm3
    
    # D[i*nl + j] += tmp[i*nj + k] * C[k*nl + j]
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm4
    
    incq %r15
    jmp .L2_k_loop
    
.L2_k_end:
    # Store D[i*nl + j]
    movq %r13, %rax
    imulq %rcx, %rax
    addq %r14, %rax
    movsd %xmm4, (%r12,%rax,8)
    
    incq %r14
    jmp .L2_j_loop
    
.L2_j_end:
    incq %r13
    jmp .L2_i_loop
    
.L2_i_end:
    
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret
