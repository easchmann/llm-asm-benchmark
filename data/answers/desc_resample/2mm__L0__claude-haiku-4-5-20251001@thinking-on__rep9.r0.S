.globl mm2
mm2:
    push %rbp
    mov %rsp, %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments: rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta
    #            r8=tmp, r9=A, [rbp+16]=B, [rbp+24]=C, [rbp+32]=D
    
    mov 16(%rbp), %r10  # B
    mov 24(%rbp), %r11  # C
    mov 32(%rbp), %r12  # D
    
    # First loop: tmp = alpha * A * B
    xor %r13d, %r13d    # i = 0
.L1_i:
    cmp %rdi, %r13
    jge .L1_i_end
    
    xor %r14d, %r14d    # j = 0
.L1_j:
    cmp %rsi, %r14
    jge .L1_j_end
    
    # tmp[i*nj + j] = 0.0
    mov %r13, %rax
    imul %rsi, %rax
    add %r14, %rax
    
    xorpd %xmm2, %xmm2
    movsd %xmm2, 0(%r8, %rax, 8)
    
    xor %r15d, %r15d    # k = 0
.L1_k:
    cmp %rdx, %r15
    jge .L1_k_end
    
    # Load A[i*nk + k]
    mov %r13, %rax
    imul %rdx, %rax
    add %r15, %rax
    movsd 0(%r9, %rax, 8), %xmm3
    
    # Load B[k*nj + j]
    mov %r15, %rax
    imul %rsi, %rax
    add %r14, %rax
    movsd 0(%r10, %rax, 8), %xmm4
    
    # tmp[i*nj + j] += alpha * A[i*nk + k] * B[k*nj + j]
    mulsd %xmm4, %xmm3
    mulsd %xmm0, %xmm3
    
    mov %r13, %rax
    imul %rsi, %rax
    add %r14, %rax
    movsd 0(%r8, %rax, 8), %xmm2
    addsd %xmm3, %xmm2
    movsd %xmm2, 0(%r8, %rax, 8)
    
    inc %r15
    jmp .L1_k
.L1_k_end:
    
    inc %r14
    jmp .L1_j
.L1_j_end:
    
    inc %r13
    jmp .L1_i
.L1_i_end:
    
    # Second loop: D = beta * D + tmp * C
    xor %r13d, %r13d    # i = 0
.L2_i:
    cmp %rdi, %r13
    jge .L2_i_end
    
    xor %r14d, %r14d    # j = 0
.L2_j:
    cmp %rcx, %r14
    jge .L2_j_end
    
    # D[i*nl + j] *= beta
    mov %r13, %rax
    imul %rcx, %rax
    add %r14, %rax
    movsd 0(%r12, %rax, 8), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, 0(%r12, %rax, 8)
    
    xor %r15d, %r15d    # k = 0
.L2_k:
    cmp %rsi, %r15
    jge .L2_k_end
    
    # Load tmp[i*nj + k]
    mov %r13, %rax
    imul %rsi, %rax
    add %r15, %rax
    movsd 0(%r8, %rax, 8), %xmm3
    
    # Load C[k*nl + j]
    mov %r15, %rax
    imul %rcx, %rax
    add %r14, %rax
    movsd 0(%r11, %rax, 8), %xmm4
    
    # D[i*nl + j] += tmp[i*nj + k] * C[k*nl + j]
    mulsd %xmm4, %xmm3
    
    mov %r13, %rax
    imul %rcx, %rax
    add %r14, %rax
    movsd 0(%r12, %rax, 8), %xmm2
    addsd %xmm3, %xmm2
    movsd %xmm2, 0(%r12, %rax, 8)
    
    inc %r15
    jmp .L2_k
.L2_k_end:
    
    inc %r14
    jmp .L2_j
.L2_j_end:
    
    inc %r13
    jmp .L2_i
.L2_i_end:
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret
