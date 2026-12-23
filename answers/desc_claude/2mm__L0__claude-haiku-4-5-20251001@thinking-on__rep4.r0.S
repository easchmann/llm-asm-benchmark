.text
.globl mm2
mm2:
    push %rbp
    mov %rsp, %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A
    # 16(%rbp) = B, 24(%rbp) = C, 32(%rbp) = D
    
    mov 16(%rbp), %r10  # B
    mov 24(%rbp), %r11  # C
    mov 32(%rbp), %r12  # D
    
    # Part 1: Compute tmp[i*nj + j] = sum_k(alpha * A[i*nk+k] * B[k*nj+j])
    xor %r13, %r13  # i = 0
    
.L_loop_i1:
    cmp %rdi, %r13
    jge .L_end_part1
    
    xor %r14, %r14  # j = 0
    
.L_loop_j1:
    cmp %rsi, %r14
    jge .L_next_i1
    
    vxorpd %xmm2, %xmm2, %xmm2  # sum = 0
    xor %r15, %r15  # k = 0
    
.L_loop_k1:
    cmp %rdx, %r15
    jge .L_store_tmp
    
    # A[i*nk + k]
    mov %r13, %rax
    imul %rdx, %rax
    add %r15, %rax
    vmovsd (%r9, %rax, 8), %xmm3
    
    # B[k*nj + j]
    mov %r15, %rax
    imul %rsi, %rax
    add %r14, %rax
    vmovsd (%r10, %rax, 8), %xmm4
    
    # sum += alpha * A[i*nk+k] * B[k*nj+j]
    vmulsd %xmm0, %xmm3, %xmm3
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    
    inc %r15
    jmp .L_loop_k1
    
.L_store_tmp:
    # tmp[i*nj + j] = sum
    mov %r13, %rax
    imul %rsi, %rax
    add %r14, %rax
    vmovsd %xmm2, (%r8, %rax, 8)
    
    inc %r14
    jmp .L_loop_j1
    
.L_next_i1:
    inc %r13
    jmp .L_loop_i1
    
.L_end_part1:
    
    # Part 2: D[i*nl + j] = D[i*nl + j] * beta + sum_k(tmp[i*nj+k] * C[k*nl+j])
    xor %r13, %r13  # i = 0
    
.L_loop_i2:
    cmp %rdi, %r13
    jge .L_end_part2
    
    xor %r14, %r14  # j = 0
    
.L_loop_j2:
    cmp %rcx, %r14
    jge .L_next_i2
    
    # Load D[i*nl + j]
    mov %r13, %rax
    imul %rcx, %rax
    add %r14, %rax
    vmovsd (%r12, %rax, 8), %xmm2
    
    # D[i*nl + j] *= beta
    vmulsd %xmm1, %xmm2, %xmm2
    
    xor %r15, %r15  # k = 0
    
.L_loop_k2:
    cmp %rsi, %r15
    jge .L_store_d
    
    # tmp[i*nj + k]
    mov %r13, %rax
    imul %rsi, %rax
    add %r15, %rax
    vmovsd (%r8, %rax, 8), %xmm3
    
    # C[k*nl + j]
    mov %r15, %rax
    imul %rcx, %rax
    add %r14, %rax
    vmovsd (%r11, %rax, 8), %xmm4
    
    # D[i*nl + j] += tmp[i*nj+k] * C[k*nl+j]
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    
    inc %r15
    jmp .L_loop_k2
    
.L_store_d:
    # Store D[i*nl + j]
    mov %r13, %rax
    imul %rcx, %rax
    add %r14, %rax
    vmovsd %xmm2, (%r12, %rax, 8)
    
    inc %r14
    jmp .L_loop_j2
    
.L_next_i2:
    inc %r13
    jmp .L_loop_i2
    
.L_end_part2:
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    mov %rbp, %rsp
    pop %rbp
    ret
