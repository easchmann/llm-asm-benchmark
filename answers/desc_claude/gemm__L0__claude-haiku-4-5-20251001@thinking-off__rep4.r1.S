.globl gemm

gemm:
    # Arguments (System V AMD64 ABI):
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # xmm0 = alpha
    # xmm1 = beta
    # rcx = C
    # r8 = A
    # r9 = B
    
    # Save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Move arguments to callee-saved registers
    # r12 = ni, r13 = nj, r14 = nk
    movq %rdi, %r12
    movq %rsi, %r13
    movq %rdx, %r14
    
    # r15 = C, rbx = A, r10 = B
    movq %rcx, %r15
    movq %r8, %rbx
    movq %r9, %r10
    
    # Save alpha and beta in callee-saved XMM registers
    movapd %xmm0, %xmm12    # alpha
    movapd %xmm1, %xmm13    # beta
    
    # rax = i (outer loop counter)
    xorq %rax, %rax
    
.L_i_loop:
    cmpq %r12, %rax
    jge .L_i_loop_done
    
    # Beta scaling pass: for (j = 0; j < nj; j++) C[i*nj + j] *= beta
    # Calculate base offset: i * nj
    movq %rax, %rcx
    imulq %r13, %rcx        # rcx = i * nj
    
    xorq %rdx, %rdx         # rdx = j (j loop counter)
    
.L_beta_loop:
    cmpq %r13, %rdx
    jge .L_beta_loop_done
    
    # Load C[i*nj + j]
    movsd (%r15, %rcx, 8), %xmm2
    # Multiply by beta
    mulsd %xmm13, %xmm2
    # Store back
    movsd %xmm2, (%r15, %rcx, 8)
    
    incq %rcx
    incq %rdx
    jmp .L_beta_loop
    
.L_beta_loop_done:
    
    # k loop: for (k = 0; k < nk; k++)
    xorq %r8, %r8           # r8 = k
    
.L_k_loop:
    cmpq %r14, %r8
    jge .L_k_loop_done
    
    # Calculate A[i*nk + k]
    movq %rax, %rcx
    imulq %r14, %rcx        # i * nk
    addq %r8, %rcx          # i * nk + k
    movsd (%rbx, %rcx, 8), %xmm3   # xmm3 = A[i*nk + k]
    
    # j loop: for (j = 0; j < nj; j++)
    xorq %rdx, %rdx         # rdx = j
    
.L_j_loop:
    cmpq %r13, %rdx
    jge .L_j_loop_done
    
    # Calculate C[i*nj + j]
    movq %rax, %rcx
    imulq %r13, %rcx        # i * nj
    addq %rdx, %rcx         # i * nj + j
    movsd (%r15, %rcx, 8), %xmm2   # xmm2 = C[i*nj + j]
    
    # Calculate B[k*nj + j]
    movq %r8, %r9
    imulq %r13, %r9         # k * nj
    addq %rdx, %r9          # k * nj + j
    movsd (%r10, %r9, 8), %xmm4    # xmm4 = B[k*nj + j]
    
    # C[i*nj + j] += alpha * A[i*nk + k] * B[k*nj + j]
    movsd %xmm3, %xmm5
    mulsd %xmm12, %xmm5            # alpha * A[i*nk + k]
    mulsd %xmm4, %xmm5             # * B[k*nj + j]
    addsd %xmm5, %xmm2
    movsd %xmm2, (%r15, %rcx, 8)
    
    incq %rdx
    jmp .L_j_loop
    
.L_j_loop_done:
    incq %r8
    jmp .L_k_loop
    
.L_k_loop_done:
    incq %rax
    jmp .L_i_loop
    
.L_i_loop_done:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
