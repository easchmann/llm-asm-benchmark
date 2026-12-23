.globl syrk
syrk:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %r12        # n
    movq %rsi, %r13        # m
    movq %rdx, %r14        # C
    movq %rcx, %r15        # A
    # xmm0 = alpha
    # xmm1 = beta
    
    xorq %r8, %r8          # i = 0
    
loop_i:
    cmpq %r12, %r8
    jge done
    
    xorq %r9, %r9          # j = 0
    
loop_j:
    cmpq %r8, %r9
    jg loop_i_next
    
    # Calculate offset for C[i][j]: (i*n + j)*8
    movq %r8, %rax
    imulq %r12, %rax
    addq %r9, %rax
    shlq $3, %rax
    
    # Load C[i][j] and multiply by beta
    movsd (%r14, %rax, 1), %xmm2
    mulsd %xmm1, %xmm2
    
    # Compute dot product of A[i] and A[j]
    xorpd %xmm3, %xmm3    # accumulator
    xorq %r10, %r10        # k = 0
    
loop_k:
    cmpq %r13, %r10
    jge dot_done
    
    # Load A[i][k]
    movq %r8, %rax
    imulq %r13, %rax
    addq %r10, %rax
    shlq $3, %rax
    movsd (%r15, %rax, 1), %xmm4
    
    # Load A[j][k]
    movq %r9, %rax
    imulq %r13, %rax
    addq %r10, %rax
    shlq $3, %rax
    movsd (%r15, %rax, 1), %xmm5
    
    # Multiply and accumulate
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    incq %r10
    jmp loop_k
    
dot_done:
    # Multiply dot product by alpha
    mulsd %xmm0, %xmm3
    # Add to beta * C[i][j]
    addsd %xmm3, %xmm2
    
    # Store result back to C[i][j]
    movq %r8, %rax
    imulq %r12, %rax
    addq %r9, %rax
    shlq $3, %rax
    movsd %xmm2, (%r14, %rax, 1)
    
    incq %r9
    jmp loop_j
    
loop_i_next:
    incq %r8
    jmp loop_i
    
done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
