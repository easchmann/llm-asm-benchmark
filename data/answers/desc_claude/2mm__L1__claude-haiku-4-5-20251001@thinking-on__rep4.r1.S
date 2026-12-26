.globl mm2
mm2:
    # Save callee-saved registers
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A
    # 40(%rsp) = B, 48(%rsp) = C, 56(%rsp) = D
    
    movq 40(%rsp), %rax   # rax = B
    movq 48(%rsp), %r10   # r10 = C
    movq 56(%rsp), %r11   # r11 = D
    
    # Part 1: tmp[i][j] = alpha * sum_k(A[i][k] * B[k][j])
    xorq %r12, %r12        # i = 0
.L_i_tmp:
    cmpq %rdi, %r12
    jge .L_done_tmp
    
    xorq %r13, %r13        # j = 0
.L_j_tmp:
    cmpq %rsi, %r13
    jge .L_next_i_tmp
    
    xorpd %xmm2, %xmm2    # sum = 0
    xorq %r14, %r14        # k = 0
.L_k_tmp:
    cmpq %rdx, %r14
    jge .L_store_tmp
    
    # Load A[i][k] = A[i*nk + k]
    movq %r12, %r15
    imulq %rdx, %r15
    addq %r14, %r15
    movsd (%r9, %r15, 8), %xmm3
    
    # Load B[k][j] = B[k*nj + j]
    movq %r14, %r15
    imulq %rsi, %r15
    addq %r13, %r15
    movsd (%rax, %r15, 8), %xmm4
    
    # Accumulate: sum += A[i][k] * B[k][j]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    incq %r14
    jmp .L_k_tmp
    
.L_store_tmp:
    # Multiply by alpha and store in tmp[i][j]
    mulsd %xmm0, %xmm2
    movq %r12, %r15
    imulq %rsi, %r15
    addq %r13, %r15
    movsd %xmm2, (%r8, %r15, 8)
    
    incq %r13
    jmp .L_j_tmp
    
.L_next_i_tmp:
    incq %r12
    jmp .L_i_tmp
    
.L_done_tmp:
    
    # Part 2: D[i][j] = beta * D[i][j] + sum_k(tmp[i][k] * C[k][j])
    xorq %r12, %r12        # i = 0
.L_i_d:
    cmpq %rdi, %r12
    jge .L_done_d
    
    xorq %r13, %r13        # j = 0
.L_j_d:
    cmpq %rcx, %r13
    jge .L_next_i_d
    
    # Load D[i][j] and multiply by beta
    movq %r12, %r15
    imulq %rcx, %r15
    addq %r13, %r15
    movsd (%r11, %r15, 8), %xmm3
    mulsd %xmm1, %xmm3
    
    xorpd %xmm2, %xmm2    # sum = 0
    xorq %r14, %r14        # k = 0
.L_k_d:
    cmpq %rsi, %r14
    jge .L_store_d
    
    # Load tmp[i][k] = tmp[i*nj + k]
    movq %r12, %r15
    imulq %rsi, %r15
    addq %r14, %r15
    movsd (%r8, %r15, 8), %xmm4
    
    # Load C[k][j] = C[k*nl + j]
    movq %r14, %r15
    imulq %rcx, %r15
    addq %r13, %r15
    movsd (%r10, %r15, 8), %xmm5
    
    # Accumulate: sum += tmp[i][k] * C[k][j]
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm2
    
    incq %r14
    jmp .L_k_d
    
.L_store_d:
    # Compute D[i][j] = beta*D[i][j] + sum and store back
    addsd %xmm2, %xmm3
    movq %r12, %r15
    imulq %rcx, %r15
    addq %r13, %r15
    movsd %xmm3, (%r11, %r15, 8)
    
    incq %r13
    jmp .L_j_d
    
.L_next_i_d:
    incq %r12
    jmp .L_i_d
    
.L_done_d:
    
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret
