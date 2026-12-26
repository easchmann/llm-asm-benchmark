.globl gemm

gemm:
    # Arguments (System V AMD64 ABI):
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # xmm0 = alpha
    # xmm1 = beta
    # rcx = C (pointer)
    # r8 = A (pointer)
    # r9 = B (pointer)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp          # Space for alpha and beta
    
    # Save arguments
    mov %rdi, %r12        # r12 = ni
    mov %rsi, %r13        # r13 = nj
    mov %rdx, %r14        # r14 = nk
    movsd %xmm0, -8(%rbp) # save alpha
    movsd %xmm1, -16(%rbp) # save beta
    mov %rcx, %r15        # r15 = C
    mov %r8, %rbx         # rbx = A
    # r9 already has B
    
    xor %rax, %rax        # i = 0
    
.loop_i:
    cmp %r12, %rax
    jge .done
    
    xor %r10, %r10        # j = 0
    
.loop_j:
    cmp %r13, %r10
    jge .next_i
    
    # Compute C[i*nj + j] = alpha * (A[i*nk:] · B[:,j]) + beta * C[i*nj + j]
    
    # Calculate sum = A[i,:] · B[:,j]
    pxor %xmm2, %xmm2     # sum = 0.0 (using xmm2)
    xor %r11, %r11        # k = 0
    
.loop_k:
    cmp %r14, %r11
    jge .after_k
    
    # Load A[i*nk + k]
    mov %rax, %rcx
    imul %r14, %rcx
    add %r11, %rcx
    movsd (%rbx, %rcx, 8), %xmm3
    
    # Load B[k*nj + j]
    mov %r11, %rcx
    imul %r13, %rcx
    add %r10, %rcx
    movsd (%r9, %rcx, 8), %xmm4
    
    # Multiply and accumulate
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r11
    jmp .loop_k
    
.after_k:
    # xmm2 now contains the dot product
    # Multiply by alpha: xmm2 = alpha * xmm2
    movsd -8(%rbp), %xmm0
    mulsd %xmm0, %xmm2
    
    # Load C[i*nj + j]
    mov %rax, %rcx
    imul %r13, %rcx
    add %r10, %rcx
    movsd (%r15, %rcx, 8), %xmm3
    
    # Multiply C by beta
    movsd -16(%rbp), %xmm1
    mulsd %xmm1, %xmm3
    
    # Add: C[i*nj + j] = beta * C[i*nj + j] + alpha * dot_product
    addsd %xmm3, %xmm2
    
    # Store result back to C[i*nj + j]
    movsd %xmm2, (%r15, %rcx, 8)
    
    inc %r10
    jmp .loop_j
    
.next_i:
    inc %rax
    jmp .loop_i
    
.done:
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
