.globl mm2
.type mm2, @function
mm2:
    # Arguments (System V calling convention):
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # rcx = nl
    # xmm0 = alpha (double)
    # xmm1 = beta (double)
    # r8 = tmp
    # r9 = A
    # r10 = B (from stack)
    # r11 = C (from stack)
    # r12 = D (from stack)
    
    # Retrieve B, C, D from stack
    mov 8(%rsp), %r10    # B
    mov 16(%rsp), %r11   # C
    mov 24(%rsp), %r12   # D
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $32, %rsp
    
    # Save alpha and beta to stack
    movsd %xmm0, (%rsp)      # alpha
    movsd %xmm1, 8(%rsp)     # beta
    
    # ni in rdi, nj in rsi, nk in rdx, nl in rcx
    # tmp in r8, A in r9, B in r10, C in r11, D in r12
    
    # First loop: compute tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    xor %r13, %r13           # i = 0
.loop_i_tmp:
    cmp %rdi, %r13
    jge .done_tmp
    
    xor %r14, %r14           # j = 0
.loop_j_tmp:
    cmp %rsi, %r14
    jge .next_i_tmp
    
    # Compute tmp[i][j]
    xorpd %xmm2, %xmm2       # sum = 0
    xor %r15, %r15           # k = 0
    
.loop_k_tmp:
    cmp %rdx, %r15
    jge .end_k_tmp
    
    # A[i][k] is at A + i*nk + k
    mov %r13, %rax
    imul %rdx, %rax
    add %r15, %rax
    movsd (%r9, %rax, 8), %xmm3
    
    # B[k][j] is at B + k*nj + j
    mov %r15, %rax
    imul %rsi, %rax
    add %r14, %rax
    movsd (%r10, %rax, 8), %xmm4
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r15
    jmp .loop_k_tmp
    
.end_k_tmp:
    # Multiply by alpha
    movsd (%rsp), %xmm0      # alpha
    mulsd %xmm0, %xmm2
    
    # Store in tmp[i][j]
    mov %r13, %rax
    imul %rsi, %rax
    add %r14, %rax
    movsd %xmm2, (%r8, %rax, 8)
    
    inc %r14
    jmp .loop_j_tmp
    
.next_i_tmp:
    inc %r13
    jmp .loop_i_tmp
    
.done_tmp:
    # Second loop: D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
    xor %r13, %r13           # i = 0
.loop_i_d:
    cmp %rdi, %r13
    jge .done_d
    
    xor %r14, %r14           # j = 0
.loop_j_d:
    cmp %rcx, %r14
    jge .next_i_d
    
    # Get D[i][j]
    mov %r13, %rax
    imul %rcx, %rax
    add %r14, %rax
    movsd (%r12, %rax, 8), %xmm5
    
    # Multiply by beta
    movsd 8(%rsp), %xmm1
    mulsd %xmm1, %xmm5
    
    # Compute sum over k
    xorpd %xmm2, %xmm2
    xor %r15, %r15
    
.loop_k_d:
    cmp %rsi, %r15
    jge .end_k_d
    
    # tmp[i][k] is at tmp + i*nj + k
    mov %r13, %rax
    imul %rsi, %rax
    add %r15, %rax
    movsd (%r8, %rax, 8), %xmm3
    
    # C[k][j] is at C + k*nl + j
    mov %r15, %rax
    imul %rcx, %rax
    add %r14, %rax
    movsd (%r11, %rax, 8), %xmm4
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r15
    jmp .loop_k_d
    
.end_k_d:
    # Add to beta * D[i][j]
    addsd %xmm2, %xmm5
    
    # Store in D[i][j]
    mov %r13, %rax
    imul %rcx, %rax
    add %r14, %rax
    movsd %xmm5, (%r12, %rax, 8)
    
    inc %r14
    jmp .loop_j_d
    
.next_i_d:
    inc %r13
    jmp .loop_i_d
    
.done_d:
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
