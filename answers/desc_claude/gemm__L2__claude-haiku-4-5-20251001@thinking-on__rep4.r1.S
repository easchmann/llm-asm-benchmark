.globl gemm
gemm:
    # Arguments (System V AMD64 ABI):
    # rdi = ni (input dimension)
    # rsi = nj (output dimension)
    # rdx = nk (inner dimension)
    # xmm0 = alpha (scaling factor for A*B)
    # xmm1 = beta (scaling factor for C)
    # rcx = pointer to C matrix
    # r8 = pointer to A matrix
    # r9 = pointer to B matrix
    #
    # Computes: C = alpha * A * B + beta * C
    # Where A is ni x nk, B is nk x nj, C is ni x nj (all row-major)
    
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    
    # Loop over rows of A (and C)
    xorq %rbx, %rbx            # i = 0
    
.L_i_loop:
    cmpq %rdi, %rbx
    jge .L_i_done
    
    # Pre-compute i*nk for accessing A
    movq %rbx, %rax
    imulq %rdx, %rax
    movq %rax, %r13            # r13 = i*nk
    
    # Pre-compute i*nj for accessing C
    movq %rbx, %rax
    imulq %rsi, %rax
    movq %rax, %r14            # r14 = i*nj
    
    # Loop over columns of B (and C)
    xorq %r12, %r12            # j = 0
    
.L_j_loop:
    cmpq %rsi, %r12
    jge .L_j_done
    
    # Compute address of C[i,j] and load it
    movq %r14, %rax
    addq %r12, %rax
    movsd (%rcx, %rax, 8), %xmm2
    
    # Multiply by beta
    mulsd %xmm1, %xmm2
    
    # Inner loop: sum over k
    xorq %r10, %r10            # k = 0
    
.L_k_loop:
    cmpq %rdx, %r10
    jge .L_k_done
    
    # Load A[i*nk + k]
    movq %r13, %rax
    addq %r10, %rax
    movsd (%r8, %rax, 8), %xmm3
    
    # Load B[k*nj + j]
    movq %r10, %rax
    imulq %rsi, %rax
    addq %r12, %rax
    movsd (%r9, %rax, 8), %xmm4
    
    # Compute alpha * A[i,k] * B[k,j]
    mulsd %xmm4, %xmm3
    mulsd %xmm0, %xmm3
    
    # Add to accumulated value
    addsd %xmm3, %xmm2
    
    # Next k
    incq %r10
    jmp .L_k_loop
    
.L_k_done:
    # Store result back to C[i,j]
    movq %r14, %rax
    addq %r12, %rax
    movsd %xmm2, (%rcx, %rax, 8)
    
    # Next j
    incq %r12
    jmp .L_j_loop
    
.L_j_done:
    # Next i
    incq %rbx
    jmp .L_i_loop
    
.L_i_done:
    # Restore callee-saved registers
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    
    ret
