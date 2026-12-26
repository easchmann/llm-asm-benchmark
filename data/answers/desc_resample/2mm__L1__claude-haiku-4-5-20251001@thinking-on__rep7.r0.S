.globl mm2
.text

mm2:
    push %rbp
    mov %rsp, %rbp
    push %r12
    push %r13
    push %r14
    
    # Load stack arguments
    mov 16(%rbp), %r10   # r10 = B
    mov 24(%rbp), %r11   # r11 = C
    mov 32(%rbp), %r12   # r12 = D
    
    # Arguments in registers:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A
    
    # Part 1: tmp[i][j] = alpha * sum(A[i][k] * B[k][j])
    xor %rax, %rax       # i = 0
.L_i1:
    cmp %rdi, %rax
    jge .L_end_i1
    
    xor %rbx, %rbx       # j = 0
.L_j1:
    cmp %rsi, %rbx
    jge .L_end_j1
    
    xorpd %xmm2, %xmm2   # sum = 0.0
    xor %r13, %r13       # k = 0
.L_k1:
    cmp %rdx, %r13
    jge .L_end_k1
    
    # Load A[i*nk + k]
    mov %rax, %r14
    imul %rdx, %r14
    add %r13, %r14
    movsd (%r9, %r14, 8), %xmm3
    
    # Load B[k*nj + j]
    mov %r13, %r14
    imul %rsi, %r14
    add %rbx, %r14
    movsd (%r10, %r14, 8), %xmm4
    
    # Accumulate sum
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r13
    jmp .L_k1
.L_end_k1:
    
    # Store tmp[i*nj + j] = alpha * sum
    mulsd %xmm0, %xmm2
    mov %rax, %r14
    imul %rsi, %r14
    add %rbx, %r14
    movsd %xmm2, (%r8, %r14, 8)
    
    inc %rbx
    jmp .L_j1
.L_end_j1:
    
    inc %rax
    jmp .L_i1
.L_end_i1:
    
    # Part 2: D[i][j] = beta * D[i][j] + sum(tmp[i][k] * C[k][j])
    xor %rax, %rax       # i = 0
.L_i2:
    cmp %rdi, %rax
    jge .L_end_i2
    
    xor %rbx, %rbx       # j = 0
.L_j2:
    cmp %rcx, %rbx
    jge .L_end_j2
    
    # Load D[i*nl + j] and multiply by beta
    mov %rax, %r14
    imul %rcx, %r14
    add %rbx, %r14
    movsd (%r12, %r14, 8), %xmm2
    mulsd %xmm1, %xmm2
    
    # Compute sum = sum(tmp[i][k] * C[k][j])
    xorpd %xmm3, %xmm3   # sum = 0.0
    xor %r13, %r13       # k = 0
.L_k2:
    cmp %rsi, %r13
    jge .L_end_k2
    
    # Load tmp[i*nj + k]
    mov %rax, %r14
    imul %rsi, %r14
    add %r13, %r14
    movsd (%r8, %r14, 8), %xmm4
    
    # Load C[k*nl + j]
    mov %r13, %r14
    imul %rcx, %r14
    add %rbx, %r14
    movsd (%r11, %r14, 8), %xmm5
    
    # Accumulate sum
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    inc %r13
    jmp .L_k2
.L_end_k2:
    
    # D[i*nl + j] = beta * D[i][j] + sum
    addsd %xmm3, %xmm2
    mov %rax, %r14
    imul %rcx, %r14
    add %rbx, %r14
    movsd %xmm2, (%r12, %r14, 8)
    
    inc %rbx
    jmp .L_j2
.L_end_j2:
    
    inc %rax
    jmp .L_i2
.L_end_i2:
    
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret
