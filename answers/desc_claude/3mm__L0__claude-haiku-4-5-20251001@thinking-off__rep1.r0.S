.globl mm3

mm3:
    # Arguments (System V x86-64 ABI):
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # rcx = nl
    # r8  = nm
    # r9  = E (double*)
    # stack+8 = A (double*)
    # stack+16 = B (double*)
    # stack+24 = F (double*)
    # stack+32 = C (double*)
    # stack+40 = D (double*)
    # stack+48 = G (double*)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Load arguments from stack
    mov 16(%rbp), %r10      # A
    mov 24(%rbp), %r11     # B
    mov 32(%rbp), %r12     # F
    mov 40(%rbp), %r13     # C
    mov 48(%rbp), %r14     # D
    mov 56(%rbp), %r15     # G
    
    # Save parameters for later use
    mov %rdi, %rbx         # ni
    mov %rsi, %r8          # nj (reusing r8 after reading nm)
    mov 8(%rbp), %r8       # nm from stack
    
    # First loop: E = A * B (ni x nj)
    xor %r9, %r9           # i = 0
loop1_i:
    cmp %rbx, %r9
    jge loop1_end
    
    xor %r10d, %r10d       # j = 0
loop1_j:
    cmp %rsi, %r10
    jge loop1_j_end
    
    # E[i*nj + j] = 0
    mov %r9, %rax
    imul %rsi, %rax
    add %r10, %rax
    movsd $0.0, %xmm0
    movsd %xmm0, -8(%r9)(%r10, 1)  # Will fix this
    
    xor %r11d, %r11d       # k = 0
loop1_k:
    cmp %rdx, %r11
    jge loop1_k_end
    
    # E[i*nj + j] += A[i*nk + k] * B[k*nj + j]
    mov 16(%rbp), %rax     # A pointer
    mov %r9, %rbx
    imul %rdx, %rbx
    add %r11, %rbx
    movsd (%rax, %rbx, 8), %xmm0
    
    mov 24(%rbp), %rax     # B pointer
    mov %r11, %rbx
    imul %rsi, %rbx
    add %r10, %rbx
    movsd (%rax, %rbx, 8), %xmm1
    
    mulsd %xmm1, %xmm0
    
    mov 8(%rbp), %rax      # E pointer
    mov %r9, %rbx
    imul %rsi, %rbx
    add %r10, %rbx
    addsd (%rax, %rbx, 8), %xmm0
    movsd %xmm0, (%rax, %rbx, 8)
    
    inc %r11
    jmp loop1_k
    
loop1_k_end:
    inc %r10
    jmp loop1_j
    
loop1_j_end:
    inc %r9
    jmp loop1_i
    
loop1_end:
    # Second loop: F = C * D (nj x nl)
    xor %r9, %r9           # i = 0
loop2_i:
    cmp %rsi, %r9
    jge loop2_end
    
    xor %r10d, %r10d       # j = 0
loop2_j:
    cmp %rcx, %r10
    jge loop2_j_end
    
    # F[i*nl + j] = 0
    xor %r11d, %r11d       # k = 0
loop2_k:
    cmp %r8, %r11
    jge loop2_k_end
    
    # F[i*nl + j] += C[i*nm + k] * D[k*nl + j]
    mov 40(%rbp), %rax     # C pointer
    mov %r9, %rbx
    imul %r8, %rbx
    add %r11, %rbx
    movsd (%rax, %rbx, 8), %xmm0
    
    mov 48(%rbp), %rax     # D pointer
    mov %r11, %rbx
    imul %rcx, %rbx
    add %r10, %rbx
    movsd (%rax, %rbx, 8), %xmm1
    
    mulsd %xmm1, %xmm0
    
    mov 32(%rbp), %rax     # F pointer
    mov %r9, %rbx
    imul %rcx, %rbx
    add %r10, %rbx
    addsd (%rax, %rbx, 8), %xmm0
    movsd %xmm0, (%rax, %rbx, 8)
    
    inc %r11
    jmp loop2_k
    
loop2_k_end:
    inc %r10
    jmp loop2_j
    
loop2_j_end:
    inc %r9
    jmp loop2_i
    
loop2_end:
    # Third loop: G = E * F (ni x nl)
    xor %r9, %r9           # i = 0
loop3_i:
    cmp %rbx, %r9          # rbx still has ni
    jge loop3_end
    
    xor %r10d, %r10d       # j = 0
loop3_j:
    cmp %rcx, %r10
    jge loop3_j_end
    
    # G[i*nl + j] = 0
    xor %r11d, %r11d       # k = 0
loop3_k:
    cmp %rsi, %r11
    jge loop3_k_end
    
    # G[i*nl + j] += E[i*nj + k] * F[k*nl + j]
    mov 8(%rbp), %rax      # E pointer
    mov %r9, %r12d
    imul %esi, %r12d
    add %r11d, %r12d
    movsd (%rax, %r12, 8), %xmm0
    
    mov 32(%rbp), %rax     # F pointer
    mov %r11, %r12
    imul %rcx, %r12
    add %r10, %r12
    movsd (%rax, %r12, 8), %xmm1
    
    mulsd %xmm1, %xmm0
    
    mov 56(%rbp), %rax     # G pointer
    mov %r9, %r12
    imul %rcx, %r12
    add %r10, %r12
    addsd (%rax, %r12, 8), %xmm0
    movsd %xmm0, (%rax, %r12, 8)
    
    inc %r11
    jmp loop3_k
    
loop3_k_end:
    inc %r10
    jmp loop3_j
    
loop3_j_end:
    inc %r9
    jmp loop3_i
    
loop3_end:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
