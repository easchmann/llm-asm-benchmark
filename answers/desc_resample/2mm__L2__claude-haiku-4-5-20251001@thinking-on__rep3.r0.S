.globl mm2
mm2:
    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A
    # [rbp+16] = B, [rbp+24] = C, [rbp+32] = D (after setup)
    
    push %rbp
    mov %rsp, %rbp
    sub $64, %rsp
    
    # Save callee-saved registers
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save XMM arguments
    movsd %xmm0, -8(%rbp)       # alpha
    movsd %xmm1, -16(%rbp)      # beta
    
    # Save pointer arguments
    mov %r8, -24(%rbp)          # tmp
    mov %r9, -32(%rbp)          # A
    mov 16(%rbp), %r12
    mov %r12, -40(%rbp)         # B
    mov 24(%rbp), %r12
    mov %r12, -48(%rbp)         # C
    mov 32(%rbp), %r12
    mov %r12, -56(%rbp)         # D
    
    # Save dimensions
    mov %rdi, -64(%rbp)         # ni
    
    # Phase 1: Compute tmp = A * B
    # For each i in [0, ni):
    #   For each j in [0, nj):
    #     tmp[i*nj + j] = sum_k A[i*nk + k] * B[k*nj + j]
    
    xor %r10, %r10              # i = 0
loop_i_1:
    cmp %rdi, %r10
    jge phase2
    
    xor %r11, %r11              # j = 0
loop_j_1:
    cmp %rsi, %r11
    jge next_i_1
    
    xorpd %xmm2, %xmm2          # sum = 0
    xor %r12, %r12              # k = 0
    
loop_k_1:
    cmp %rdx, %r12
    jge store_tmp
    
    # Compute A[i*nk + k]
    mov %r10, %r13
    imul %rdx, %r13             # r13 = i * nk
    add %r12, %r13              # r13 = i * nk + k
    mov -32(%rbp), %r14         # r14 = A
    movsd (%r14, %r13, 8), %xmm3
    
    # Compute B[k*nj + j]
    mov %r12, %r13
    imul %rsi, %r13             # r13 = k * nj
    add %r11, %r13              # r13 = k * nj + j
    mov -40(%rbp), %r14         # r14 = B
    movsd (%r14, %r13, 8), %xmm4
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r12
    jmp loop_k_1
    
store_tmp:
    # Store tmp[i*nj + j]
    mov %r10, %r13
    imul %rsi, %r13             # r13 = i * nj
    add %r11, %r13              # r13 = i * nj + j
    mov -24(%rbp), %r14         # r14 = tmp
    movsd %xmm2, (%r14, %r13, 8)
    
    inc %r11
    jmp loop_j_1
    
next_i_1:
    inc %r10
    jmp loop_i_1
    
phase2:
    # Phase 2: Compute D = alpha * tmp * C + beta * D
    # For each i in [0, ni):
    #   For each l in [0, nl):
    #     sum = sum_j tmp[i*nj + j] * C[j*nl + l]
    #     D[i*nl + l] = alpha * sum + beta * D[i*nl + l]
    
    xor %r10, %r10              # i = 0
    
loop_i_2:
    cmp %rdi, %r10
    jge done
    
    xor %r15, %r15              # l = 0
    
loop_l_2:
    cmp %rcx, %r15
    jge next_i_2
    
    xorpd %xmm2, %xmm2          # sum = 0
    xor %r12, %r12              # j = 0
    
loop_j_2:
    cmp %rsi, %r12
    jge compute_d
    
    # Compute tmp[i*nj + j]
    mov %r10, %r13
    imul %rsi, %r13             # r13 = i * nj
    add %r12, %r13              # r13 = i * nj + j
    mov -24(%rbp), %r14         # r14 = tmp
    movsd (%r14, %r13, 8), %xmm3
    
    # Compute C[j*nl + l]
    mov %r12, %r13
    imul %rcx, %r13             # r13 = j * nl
    add %r15, %r13              # r13 = j * nl + l
    mov -48(%rbp), %r14         # r14 = C
    movsd (%r14, %r13, 8), %xmm4
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r12
    jmp loop_j_2
    
compute_d:
    # Compute D[i*nl + l] address
    mov %r10, %r13
    imul %rcx, %r13             # r13 = i * nl
    add %r15, %r13              # r13 = i * nl + l
    
    # Load D[i*nl + l]
    mov -56(%rbp), %r14         # r14 = D
    movsd (%r14, %r13, 8), %xmm3
    
    # Compute alpha * sum
    movsd -8(%rbp), %xmm0
    movsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    
    # Compute beta * D[i*nl + l]
    movsd -16(%rbp), %xmm0
    mulsd %xmm0, %xmm3
    
    # D[i*nl + l] = alpha * sum + beta * D[i*nl + l]
    addsd %xmm3, %xmm1
    
    movsd %xmm1, (%r14, %r13, 8)
    
    inc %r15
    jmp loop_l_2
    
next_i_2:
    inc %r10
    jmp loop_i_2
    
done:
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    
    mov %rbp, %rsp
    pop %rbp
    ret
