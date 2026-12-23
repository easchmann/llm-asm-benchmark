.globl gemm
gemm:
    # Parameters (System V AMD64 ABI):
    # rdi = ni, rsi = nj, rdx = nk
    # xmm0 = alpha, xmm1 = beta
    # rcx = C, r8 = A, r9 = B
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    pushq %r13
    
    xorq %r11, %r11          # i = 0
loop_i:
    cmpq %rdi, %r11
    jge done
    
    # First loop: multiply C[i][j] by beta for all j
    xorq %r12, %r12          # j = 0
loop_j_beta:
    cmpq %rsi, %r12
    jge end_beta
    
    # C[i*nj + j] *= beta
    movq %r11, %rax
    imulq %rsi, %rax         # rax = i * nj
    addq %r12, %rax          # rax = i*nj + j
    movsd (%rcx,%rax,8), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%rcx,%rax,8)
    
    incq %r12
    jmp loop_j_beta
    
end_beta:
    # Second loop: k loop for contraction
    xorq %r13, %r13          # k = 0
loop_k:
    cmpq %rdx, %r13
    jge end_k
    
    # Load A[i*nk + k] and multiply by alpha
    movq %r11, %rax
    imulq %rdx, %rax         # rax = i * nk
    addq %r13, %rax          # rax = i*nk + k
    movsd (%r8,%rax,8), %xmm2
    mulsd %xmm0, %xmm2       # xmm2 = alpha * A[i*nk + k]
    
    # Inner j loop
    xorq %r12, %r12          # j = 0
loop_j_k:
    cmpq %rsi, %r12
    jge end_j_k
    
    # Calculate C index: i*nj + j
    movq %r11, %rax
    imulq %rsi, %rax         # rax = i * nj
    addq %r12, %rax          # rax = i*nj + j
    
    # Calculate B index: k*nj + j
    movq %r13, %r10
    imulq %rsi, %r10         # r10 = k * nj
    addq %r12, %r10          # r10 = k*nj + j
    
    # C[i*nj + j] += alpha * A[i*nk + k] * B[k*nj + j]
    movsd (%r9,%r10,8), %xmm3
    mulsd %xmm2, %xmm3
    movsd (%rcx,%rax,8), %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%rcx,%rax,8)
    
    incq %r12
    jmp loop_j_k
    
end_j_k:
    incq %r13
    jmp loop_k
    
end_k:
    incq %r11
    jmp loop_i
    
done:
    popq %r13
    popq %r12
    popq %rbp
    retq
