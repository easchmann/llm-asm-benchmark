.globl mm2
mm2:
    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A
    # [rsp + 8] = B, [rsp + 16] = C, [rsp + 24] = D

    pushq %rbp
    movq %rsp, %rbp
    subq $32, %rsp
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Load stack arguments
    movq 16(%rbp), %r10   # B
    movq 24(%rbp), %r11   # C
    movq 32(%rbp), %r12   # D
    
    # First loop: tmp[i][j] = alpha * sum_k(A[i][k] * B[k][j])
    xorq %r13, %r13      # i = 0

loop_i1:
    cmpq %rdi, %r13
    jge end_first_loop
    
    xorq %r14, %r14      # j = 0
    
loop_j1:
    cmpq %rsi, %r14
    jge end_loop_j1
    
    xorpd %xmm2, %xmm2   # accumulator = 0
    xorq %r15, %r15      # k = 0
    
loop_k1:
    cmpq %rdx, %r15
    jge end_loop_k1
    
    # Load A[i][k]
    movq %r13, %rax
    imulq %rdx, %rax
    addq %r15, %rax
    movsd (%r9, %rax, 8), %xmm3
    
    # Load B[k][j]
    movq %r15, %rax
    imulq %rsi, %rax
    addq %r14, %rax
    movsd (%r10, %rax, 8), %xmm4
    
    # Accumulate
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    incq %r15
    jmp loop_k1
    
end_loop_k1:
    # tmp[i][j] = alpha * sum
    mulsd %xmm0, %xmm2
    
    # Store tmp[i][j]
    movq %r13, %rax
    imulq %rsi, %rax
    addq %r14, %rax
    movsd %xmm2, (%r8, %rax, 8)
    
    incq %r14
    jmp loop_j1
    
end_loop_j1:
    incq %r13
    jmp loop_i1
    
end_first_loop:
    
    # Second loop: D[i][j] = beta * D[i][j] + sum_k(tmp[i][k] * C[k][j])
    xorq %r13, %r13      # i = 0
    
loop_i2:
    cmpq %rdi, %r13
    jge end_second_loop
    
    xorq %r14, %r14      # j = 0
    
loop_j2:
    cmpq %rcx, %r14
    jge end_loop_j2
    
    # Load D[i][j]
    movq %r13, %rax
    imulq %rcx, %rax
    addq %r14, %rax
    movsd (%r12, %rax, 8), %xmm3
    
    # D[i][j] *= beta
    mulsd %xmm1, %xmm3
    
    # Initialize sum accumulator
    xorpd %xmm2, %xmm2
    xorq %r15, %r15      # k = 0
    
loop_k2:
    cmpq %rsi, %r15
    jge end_loop_k2
    
    # Load tmp[i][k]
    movq %r13, %rax
    imulq %rsi, %rax
    addq %r15, %rax
    movsd (%r8, %rax, 8), %xmm4
    
    # Load C[k][j]
    movq %r15, %rax
    imulq %rcx, %rax
    addq %r14, %rax
    movsd (%r11, %rax, 8), %xmm5
    
    # Accumulate
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm2
    
    incq %r15
    jmp loop_k2
    
end_loop_k2:
    # D[i][j] = beta * D[i][j] + sum
    addsd %xmm2, %xmm3
    
    # Store D[i][j]
    movq %r13, %rax
    imulq %rcx, %rax
    addq %r14, %rax
    movsd %xmm3, (%r12, %rax, 8)
    
    incq %r14
    jmp loop_j2
    
end_loop_j2:
    incq %r13
    jmp loop_i2
    
end_second_loop:
    
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    
    addq $32, %rsp
    popq %rbp
    ret
