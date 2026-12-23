.globl mm2
.text

mm2:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $32, %rsp
    
    # Save alpha and beta
    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    
    # Load array pointers
    movq 16(%rbp), %r8   # r8 = tmp
    movq 24(%rbp), %r9   # r9 = A
    movq 32(%rbp), %r10  # r10 = B
    movq 40(%rbp), %r11  # r11 = C
    movq 48(%rbp), %r12  # r12 = D
    
    # Step 1: Compute tmp = alpha * (A * B)
    xorq %r13, %r13       # i = 0
.L_i1:
    cmpq %rdi, %r13
    jge .L_i1_end
    
    xorq %r14, %r14       # j = 0
.L_j1:
    cmpq %rsi, %r14
    jge .L_j1_end
    
    # Compute sum = sum_k(A[i*nk+k] * B[k*nj+j])
    pxor %xmm2, %xmm2     # sum = 0
    xorq %r15, %r15       # k = 0
.L_k1:
    cmpq %rdx, %r15
    jge .L_k1_end
    
    # Load A[i*nk+k]
    movq %r13, %rax
    imulq %rdx, %rax
    addq %r15, %rax
    movsd (%r9, %rax, 8), %xmm3
    
    # Load B[k*nj+j]
    movq %r15, %rax
    imulq %rsi, %rax
    addq %r14, %rax
    movsd (%r10, %rax, 8), %xmm4
    
    # sum += A[i*nk+k] * B[k*nj+j]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    incq %r15
    jmp .L_k1
.L_k1_end:
    
    # tmp[i*nj+j] = alpha * sum
    mulsd %xmm6, %xmm2
    movq %r13, %rax
    imulq %rsi, %rax
    addq %r14, %rax
    movsd %xmm2, (%r8, %rax, 8)
    
    incq %r14
    jmp .L_j1
.L_j1_end:
    
    incq %r13
    jmp .L_i1
.L_i1_end:
    
    # Step 2: Compute D = beta * D + (tmp * C)
    xorq %r13, %r13       # i = 0
.L_i2:
    cmpq %rdi, %r13
    jge .L_i2_end
    
    xorq %r14, %r14       # l = 0
.L_j2:
    cmpq %rcx, %r14
    jge .L_j2_end
    
    # Load beta * D[i*nl+l]
    movq %r13, %rax
    imulq %rcx, %rax
    addq %r14, %rax
    movsd (%r12, %rax, 8), %xmm2
    mulsd %xmm7, %xmm2
    
    # Compute sum = sum_k(tmp[i*nj+k] * C[k*nl+l])
    pxor %xmm3, %xmm3     # sum = 0
    xorq %r15, %r15       # k = 0
.L_k2:
    cmpq %rsi, %r15
    jge .L_k2_end
    
    # Load tmp[i*nj+k]
    movq %r13, %rax
    imulq %rsi, %rax
    addq %r15, %rax
    movsd (%r8, %rax, 8), %xmm4
    
    # Load C[k*nl+l]
    movq %r15, %rax
    imulq %rcx, %rax
    addq %r14, %rax
    movsd (%r11, %rax, 8), %xmm5
    
    # sum += tmp[i*nj+k] * C[k*nl+l]
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    incq %r15
    jmp .L_k2
.L_k2_end:
    
    # D[i*nl+l] = beta * D[i*nl+l] + sum
    addsd %xmm3, %xmm2
    movq %r13, %rax
    imulq %rcx, %rax
    addq %r14, %rax
    movsd %xmm2, (%r12, %rax, 8)
    
    incq %r14
    jmp .L_j2
.L_j2_end:
    
    incq %r13
    jmp .L_i2
.L_i2_end:
    
    # Restore and return
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
