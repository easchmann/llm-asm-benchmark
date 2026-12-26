.globl mm2
mm2:
    pushq %rbp
    movq %rsp, %rbp
    
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Load pointers from stack
    movq 16(%rbp), %r10  # r10 = B
    movq 24(%rbp), %r11  # r11 = C
    movq 32(%rbp), %r12  # r12 = D
    
    # First loop: tmp = alpha * A * B
    # for i from 0 to ni-1
    xorq %r13, %r13
.L_i1:
    cmpq %rdi, %r13
    jge .L_i1_end
    
    # for j from 0 to nj-1
    xorq %r14, %r14
.L_j1:
    cmpq %rsi, %r14
    jge .L_j1_end
    
    # tmp[i*nj + j] = 0.0
    pxor %xmm2, %xmm2
    
    # for k from 0 to nk-1
    xorq %r15, %r15
.L_k1:
    cmpq %rdx, %r15
    jge .L_k1_end
    
    # A[i*nk + k]
    movq %r13, %rax
    imulq %rdx, %rax
    addq %r15, %rax
    movsd (%r9,%rax,8), %xmm3
    
    # B[k*nj + j]
    movq %r15, %rax
    imulq %rsi, %rax
    addq %r14, %rax
    movsd (%r10,%rax,8), %xmm4
    
    # tmp[i*nj+j] += alpha * A[i*nk+k] * B[k*nj+j]
    movsd %xmm0, %xmm5
    mulsd %xmm3, %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm2
    
    incq %r15
    jmp .L_k1
    
.L_k1_end:
    # Store tmp[i*nj+j]
    movq %r13, %rax
    imulq %rsi, %rax
    addq %r14, %rax
    movsd %xmm2, (%r8,%rax,8)
    
    incq %r14
    jmp .L_j1
    
.L_j1_end:
    incq %r13
    jmp .L_i1
    
.L_i1_end:
    
    # Second loop: D = beta * D + tmp * C
    # for i from 0 to ni-1
    xorq %r13, %r13
.L_i2:
    cmpq %rdi, %r13
    jge .L_i2_end
    
    # for j from 0 to nl-1
    xorq %r14, %r14
.L_j2:
    cmpq %rcx, %r14
    jge .L_j2_end
    
    # D[i*nl + j] *= beta
    movq %r13, %rax
    imulq %rcx, %rax
    addq %r14, %rax
    movsd (%r12,%rax,8), %xmm2
    mulsd %xmm1, %xmm2
    
    # Initialize accumulator for inner loop
    pxor %xmm3, %xmm3
    
    # for k from 0 to nj-1
    xorq %r15, %r15
.L_k2:
    cmpq %rsi, %r15
    jge .L_k2_end
    
    # tmp[i*nj + k]
    movq %r13, %rax
    imulq %rsi, %rax
    addq %r15, %rax
    movsd (%r8,%rax,8), %xmm4
    
    # C[k*nl + j]
    movq %r15, %rax
    imulq %rcx, %rax
    addq %r14, %rax
    movsd (%r11,%rax,8), %xmm5
    
    # D[i*nl+j] += tmp[i*nj+k] * C[k*nl+j]
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    incq %r15
    jmp .L_k2
    
.L_k2_end:
    # D[i*nl+j] = D[i*nl+j]*beta + accumulator
    addsd %xmm3, %xmm2
    
    # Store D[i*nl+j]
    movq %r13, %rax
    imulq %rcx, %rax
    addq %r14, %rax
    movsd %xmm2, (%r12,%rax,8)
    
    incq %r14
    jmp .L_j2
    
.L_j2_end:
    incq %r13
    jmp .L_i2
    
.L_i2_end:
    
    # Restore registers and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq
