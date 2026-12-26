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
    
    # Save callee-saved registers we'll use
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # r12 = ni, r13 = nj, r14 = nk
    movq %rdi, %r12
    movq %rsi, %r13
    movq %rdx, %r14
    
    # r15 = C, rbx = A, r10 = B (already in r9)
    movq %rcx, %r15
    movq %r8, %rbx
    movq %r9, %r10
    
    # Broadcast beta and alpha to xmm registers for repeated use
    movapd %xmm1, %xmm10    # beta in xmm10
    movapd %xmm0, %xmm11    # alpha in xmm11
    
    # Outer loop: for (i = 0; i < ni; i++)
    xorq %rax, %rax         # i = 0
    
.L_i_loop:
    cmpq %r12, %rax
    jge .L_i_loop_end
    
    # Multiply row i of C by beta
    # for (j = 0; j < nj; j++) C[i*nj + j] *= beta
    movq %rax, %rbx         # i
    imulq %r13, %rbx        # i * nj (offset into C for row i)
    
    xorq %rcx, %rcx         # j = 0
.L_beta_loop:
    cmpq %r13, %rcx
    jge .L_beta_loop_end
    
    movsd (%r15, %rbx, 8), %xmm2   # C[i*nj + j]
    mulsd %xmm10, %xmm2             # C[i*nj + j] * beta
    movsd %xmm2, (%r15, %rbx, 8)   # Store back
    
    incq %rbx
    incq %rcx
    jmp .L_beta_loop
    
.L_beta_loop_end:
    
    # Inner loops: for (k = 0; k < nk; k++)
    #                  for (j = 0; j < nj; j++)
    #                      C[i*nj + j] += alpha * A[i*nk + k] * B[k*nj + j]
    
    xorq %r8, %r8           # k = 0
    
.L_k_loop:
    cmpq %r14, %r8
    jge .L_k_loop_end
    
    # Calculate A[i*nk + k]
    movq %rax, %rdx         # i
    imulq %r14, %rdx        # i * nk
    addq %r8, %rdx          # i * nk + k
    movsd (%rbx, %rdx, 8), %xmm3   # Load A[i*nk + k] (rbx still points to A)
    movq %rbx, %r9          # Restore A pointer
    
    # Wait, we overwrote rbx. Let me refactor.
    
    movq $0, %rax           # Start over with cleaner register usage
    jmp .L_gemm_start
    
.L_gemm_start:
    # rdi = ni, rsi = nj, rdx = nk, rcx = C, r8 = A, r9 = B
    # xmm0 = alpha, xmm1 = beta
    
    # Use cleaner register allocation
    # r12 = ni, r13 = nj, r14 = nk
    # r15 = C, rbx = A, r10 = B
    movq %rdi, %r12
    movq %rsi, %r13
    movq %rdx, %r14
    movq %rcx, %r15
    movq %r8, %rbx
    movq %r9, %r10
    
    # Broadcast beta and alpha
    movapd %xmm1, %xmm10
    movapd %xmm0, %xmm11
    
    xorq %rax, %rax         # i = 0
    
.L_i_loop_v2:
    cmpq %r12, %rax
    jge .L_done
    
    # Beta scaling pass
    movq %rax, %rcx         # i
    imulq %r13, %rcx        # i * nj
    xorq %rdx, %rdx         # j = 0
    
.L_beta_v2:
    cmpq %r13, %rdx
    jge .L_beta_v2_end
    
    movsd (%r15, %rcx, 8), %xmm2
    mulsd %xmm10, %xmm2
    movsd %xmm2, (%r15, %rcx, 8)
    
    incq %rcx
    incq %rdx
    jmp .L_beta_v2
    
.L_beta_v2_end:
    
    # k loop
    xorq %r8, %r8           # k = 0
    
.L_k_loop_v2:
    cmpq %r14, %r8
    jge .L_k_loop_v2_end
    
    # A[i*nk + k]
    movq %rax, %rcx         # i
    imulq %r14, %rcx        # i * nk
    addq %r8, %rcx          # i * nk + k
    movsd (%rbx, %rcx, 8), %xmm3   # xmm3 = A[i*nk + k]
    
    # j loop
    xorq %rdx, %rdx         # j = 0
    
.L_j_loop_v2:
    cmpq %r13, %rdx
    jge .L_j_loop_v2_end
    
    # C[i*nj + j]
    movq %rax, %rcx         # i
    imulq %r13, %rcx        # i * nj
    addq %rdx, %rcx         # i * nj + j
    movsd (%r15, %rcx, 8), %xmm2   # xmm2 = C[i*nj + j]
    
    # B[k*nj + j]
    movq %r8, %r9           # k
    imulq %r13, %r9         # k * nj
    addq %rdx, %r9          # k * nj + j
    movsd (%r10, %r9, 8), %xmm4    # xmm4 = B[k*nj + j]
    
    # C[i*nj + j] += alpha * A[i*nk + k] * B[k*nj + j]
    movsd %xmm3, %xmm5
    mulsd %xmm11, %xmm5            # alpha * A[i*nk + k]
    mulsd %xmm4, %xmm5             # * B[k*nj + j]
    addsd %xmm5, %xmm2             # add to C[i*nj + j]
    movsd %xmm2, (%r15, %rcx, 8)   # store back
    
    incq %rdx
    jmp .L_j_loop_v2
    
.L_j_loop_v2_end:
    incq %r8
    jmp .L_k_loop_v2
    
.L_k_loop_v2_end:
    incq %rax
    jmp .L_i_loop_v2
    
.L_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
