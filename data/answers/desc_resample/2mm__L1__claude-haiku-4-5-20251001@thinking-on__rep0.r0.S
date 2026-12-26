.globl mm2
mm2:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Load additional arguments from stack
    mov 16(%rbp), %r10  # B
    mov 24(%rbp), %r11  # C
    mov 32(%rbp), %r12  # D
    
    # Part 1: tmp = alpha * (A @ B)
    xor %r13, %r13      # i
    
.L1_i:
    cmp %rdi, %r13
    jge .L2_start
    
    xor %r14, %r14      # j
    
.L1_j:
    cmp %rsi, %r14
    jge .L1_i_next
    
    xorpd %xmm2, %xmm2  # sum
    xor %r15, %r15      # k
    
.L1_k:
    cmp %rdx, %r15
    jge .L1_k_done
    
    # A[i*nk + k]
    mov %r13, %rax
    imul %rdx, %rax
    add %r15, %rax
    movsd (%r9,%rax,8), %xmm3
    
    # B[k*nj + j]
    mov %r15, %rax
    imul %rsi, %rax
    add %r14, %rax
    movsd (%r10,%rax,8), %xmm6
    
    mulsd %xmm6, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r15
    jmp .L1_k
    
.L1_k_done:
    mulsd %xmm0, %xmm2
    
    # tmp[i*nj + j]
    mov %r13, %rax
    imul %rsi, %rax
    add %r14, %rax
    movsd %xmm2, (%r8,%rax,8)
    
    inc %r14
    jmp .L1_j
    
.L1_i_next:
    inc %r13
    jmp .L1_i
    
.L2_start:
    # Part 2: D = beta * D + tmp @ C
    xor %r13, %r13      # i
    
.L2_i:
    cmp %rdi, %r13
    jge .L_done
    
    xor %r14, %r14      # j
    
.L2_j:
    cmp %rcx, %r14
    jge .L2_i_next
    
    # D[i*nl + j]
    mov %r13, %rax
    imul %rcx, %rax
    add %r14, %rax
    movsd (%r12,%rax,8), %xmm2
    
    mulsd %xmm1, %xmm2
    
    xorpd %xmm3, %xmm3  # sum
    xor %r15, %r15      # k
    
.L2_k:
    cmp %rsi, %r15
    jge .L2_k_done
    
    # tmp[i*nj + k]
    mov %r13, %rax
    imul %rsi, %rax
    add %r15, %rax
    movsd (%r8,%rax,8), %xmm6
    
    # C[k*nl + j]
    mov %r15, %rax
    imul %rcx, %rax
    add %r14, %rax
    movsd (%r11,%rax,8), %xmm7
    
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm3
    
    inc %r15
    jmp .L2_k
    
.L2_k_done:
    addsd %xmm3, %xmm2
    
    # D[i*nl + j]
    mov %r13, %rax
    imul %rcx, %rax
    add %r14, %rax
    movsd %xmm2, (%r12,%rax,8)
    
    inc %r14
    jmp .L2_j
    
.L2_i_next:
    inc %r13
    jmp .L2_i
    
.L_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
