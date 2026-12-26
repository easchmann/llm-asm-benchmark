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
    
    # Load pointers from stack
    movq 16(%rbp), %r8   # tmp
    movq 24(%rbp), %r9   # A
    movq 32(%rbp), %r10  # B
    movq 40(%rbp), %r11  # C
    movq 48(%rbp), %r12  # D
    
    # Save alpha and beta
    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    
    # Step 1: tmp[i,j] = alpha * sum_k(A[i,k] * B[k,j])
    xorq %r13, %r13
.L_i1_loop:
    cmpq %rdi, %r13
    jge .L_i1_done
    
    xorq %r14, %r14
.L_j1_loop:
    cmpq %rsi, %r14
    jge .L_j1_done
    
    pxor %xmm2, %xmm2
    xorq %r15, %r15
.L_k1_loop:
    cmpq %rdx, %r15
    jge .L_k1_done
    
    # A[i*nk+k]
    movq %r13, %rax
    imulq %rdx, %rax
    addq %r15, %rax
    movsd 0(%r9,%rax,8), %xmm3
    
    # B[k*nj+j]
    movq %r15, %rax
    imulq %rsi, %rax
    addq %r14, %rax
    movsd 0(%r10,%rax,8), %xmm4
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    incq %r15
    jmp .L_k1_loop
.L_k1_done:
    
    # tmp[i*nj+j] = alpha * sum
    mulsd %xmm6, %xmm2
    movq %r13, %rax
    imulq %rsi, %rax
    addq %r14, %rax
    movsd %xmm2, 0(%r8,%rax,8)
    
    incq %r14
    jmp .L_j1_loop
.L_j1_done:
    
    incq %r13
    jmp .L_i1_loop
.L_i1_done:
    
    # Step 2: D[i,l] = beta*D[i,l] + sum_j(tmp[i,j] * C[j,l])
    xorq %r13, %r13
.L_i2_loop:
    cmpq %rdi, %r13
    jge .L_i2_done
    
    xorq %r14, %r14
.L_l2_loop:
    cmpq %rcx, %r14
    jge .L_l2_done
    
    # Load beta * D[i*nl+l]
    movq %r13, %rax
    imulq %rcx, %rax
    addq %r14, %rax
    movsd 0(%r12,%rax,8), %xmm2
    mulsd %xmm7, %xmm2
    
    pxor %xmm3, %xmm3
    xorq %r15, %r15
.L_j2_loop:
    cmpq %rsi, %r15
    jge .L_j2_done
    
    # tmp[i*nj+j]
    movq %r13, %rax
    imulq %rsi, %rax
    addq %r15, %rax
    movsd 0(%r8,%rax,8), %xmm4
    
    # C[j*nl+l]
    movq %r15, %rax
    imulq %rcx, %rax
    addq %r14, %rax
    movsd 0(%r11,%rax,8), %xmm5
    
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    incq %r15
    jmp .L_j2_loop
.L_j2_done:
    
    addsd %xmm3, %xmm2
    movq %r13, %rax
    imulq %rcx, %rax
    addq %r14, %rax
    movsd %xmm2, 0(%r12,%rax,8)
    
    incq %r14
    jmp .L_l2_loop
.L_l2_done:
    
    incq %r13
    jmp .L_i2_loop
.L_i2_done:
    
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
