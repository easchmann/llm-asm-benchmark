.globl mm2
.text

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
    # [rbp+16] = B, [rbp+24] = C, [rbp+32] = D
    
    mov 16(%rbp), %r10  # B
    mov 24(%rbp), %r11  # C
    mov 32(%rbp), %r12  # D
    
    # Phase 1: tmp = alpha * (A @ B)
    xor %r13, %r13      # i = 0
.L_tmp_i:
    cmp %rdi, %r13
    jge .L_tmp_i_done
    
    xor %r14, %r14      # j = 0
.L_tmp_j:
    cmp %rsi, %r14
    jge .L_tmp_j_done
    
    pxor %xmm2, %xmm2   # sum = 0
    xor %r15, %r15      # k = 0
    
.L_tmp_k:
    cmp %rdx, %r15
    jge .L_tmp_k_done
    
    # Load A[i][k] at offset (i*nk + k)*8
    mov %r13, %rax
    imul %rdx, %rax
    add %r15, %rax
    movsd (%r9, %rax, 8), %xmm3
    
    # Load B[k][j] at offset (k*nj + j)*8
    mov %r15, %rax
    imul %rsi, %rax
    add %r14, %rax
    movsd (%r10, %rax, 8), %xmm4
    
    # sum += A[i][k] * B[k][j]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r15
    jmp .L_tmp_k
    
.L_tmp_k_done:
    # tmp[i][j] = alpha * sum
    mulsd %xmm0, %xmm2
    
    mov %r13, %rax
    imul %rsi, %rax
    add %r14, %rax
    movsd %xmm2, (%r8, %rax, 8)
    
    inc %r14
    jmp .L_tmp_j
    
.L_tmp_j_done:
    inc %r13
    jmp .L_tmp_i
    
.L_tmp_i_done:
    
    # Phase 2: D = beta * D + (tmp @ C)
    xor %r13, %r13      # i = 0
.L_D_i:
    cmp %rdi, %r13
    jge .L_D_i_done
    
    xor %r14, %r14      # j = 0
.L_D_j:
    cmp %rcx, %r14
    jge .L_D_j_done
    
    # Load and scale D[i][j] by beta
    mov %r13, %rax
    imul %rcx, %rax
    add %r14, %rax
    movsd (%r12, %rax, 8), %xmm2
    mulsd %xmm1, %xmm2
    
    # sum = 0
    pxor %xmm3, %xmm3
    xor %r15, %r15      # k = 0
    
.L_D_k:
    cmp %rsi, %r15      # nj
    jge .L_D_k_done
    
    # Load tmp[i][k] at offset (i*nj + k)*8
    mov %r13, %rax
    imul %rsi, %rax
    add %r15, %rax
    movsd (%r8, %rax, 8), %xmm4
    
    # Load C[k][j] at offset (k*nl + j)*8
    mov %r15, %rax
    imul %rcx, %rax
    add %r14, %rax
    movsd (%r11, %rax, 8), %xmm5
    
    # sum += tmp[i][k] * C[k][j]
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    inc %r15
    jmp .L_D_k
    
.L_D_k_done:
    # D[i][j] = beta*D[i][j] + sum
    addsd %xmm3, %xmm2
    
    mov %r13, %rax
    imul %rcx, %rax
    add %r14, %rax
    movsd %xmm2, (%r12, %rax, 8)
    
    inc %r14
    jmp .L_D_j
    
.L_D_j_done:
    inc %r13
    jmp .L_D_i
    
.L_D_i_done:
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret
