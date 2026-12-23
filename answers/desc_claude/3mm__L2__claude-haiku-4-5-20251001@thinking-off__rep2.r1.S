.globl mm3
.text
mm3:
    # Arguments (System V AMD64 ABI):
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # rcx = nl
    # r8  = nm
    # r9  = E
    # rsp+8 (at entry) = A
    # rsp+16 = B
    # rsp+24 = F
    # rsp+32 = C
    # rsp+40 = D
    # rsp+48 = G
    
    push %rbp
    mov %rsp, %rbp
    sub $64, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments in callee-saved registers
    mov %rdi, %r12      # ni
    mov %rsi, %r13     # nj
    mov %rdx, %r14     # nk
    mov %rcx, %r15     # nl
    mov %r8, %rbx      # nm
    mov %r9, %r10      # E pointer
    
    # Access stack arguments from original call frame
    mov 16(%rbp), %r8   # A
    mov 24(%rbp), %rax  # B
    mov 32(%rbp), %r9   # F
    mov 40(%rbp), %rcx  # C
    mov 48(%rbp), %rdx  # D
    mov 56(%rbp), %rsi  # G
    
    # Save on stack for later use
    mov %r8, -8(%rbp)   # A
    mov %rax, -16(%rbp) # B
    mov %r9, -24(%rbp)  # F
    mov %rcx, -32(%rbp) # C
    mov %rdx, -40(%rbp) # D
    mov %rsi, -48(%rbp) # G
    
    # Step 1: Compute E = A * B (ni x nj)
    xor %r8, %r8        # i = 0
loop_e_i:
    cmp %r12, %r8
    jge done_e
    
    xor %r9, %r9        # j = 0
loop_e_j:
    cmp %r13, %r9
    jge next_e_i
    
    xorpd %xmm0, %xmm0  # sum = 0
    xor %rax, %rax      # k = 0
loop_e_k:
    cmp %r14, %rax
    jge store_e
    
    # A[i][k] at -8(%rbp) + (i * nk + k) * 8
    mov %r8, %rcx
    imul %r14, %rcx
    add %rax, %rcx
    shl $3, %rcx
    mov -8(%rbp), %rdx
    movsd (%rdx,%rcx), %xmm1
    
    # B[k][j] at -16(%rbp) + (k * nj + j) * 8
    mov %rax, %rcx
    imul %r13, %rcx
    add %r9, %rcx
    shl $3, %rcx
    mov -16(%rbp), %rdx
    movsd (%rdx,%rcx), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rax
    jmp loop_e_k
    
store_e:
    mov %r8, %rcx
    imul %r13, %rcx
    add %r9, %rcx
    shl $3, %rcx
    movsd %xmm0, (%r10,%rcx)
    
    inc %r9
    jmp loop_e_j
    
next_e_i:
    inc %r8
    jmp loop_e_i
    
done_e:
    # Step 2: Compute F = C * D (nj x nl)
    xor %r8, %r8        # i = 0
loop_f_i:
    cmp %r13, %r8
    jge done_f
    
    xor %r9, %r9        # j = 0
loop_f_j:
    cmp %r15, %r9
    jge next_f_i
    
    xorpd %xmm0, %xmm0  # sum = 0
    xor %rax, %rax      # k = 0
loop_f_k:
    cmp %rbx, %rax
    jge store_f
    
    # C[i][k] at -32(%rbp) + (i * nm + k) * 8
    mov %r8, %rcx
    imul %rbx, %rcx
    add %rax, %rcx
    shl $3, %rcx
    mov -32(%rbp), %rdx
    movsd (%rdx,%rcx), %xmm1
    
    # D[k][j] at -40(%rbp) + (k * nl + j) * 8
    mov %rax, %rcx
    imul %r15, %rcx
    add %r9, %rcx
    shl $3, %rcx
    mov -40(%rbp), %rdx
    movsd (%rdx,%rcx), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rax
    jmp loop_f_k
    
store_f:
    mov %r8, %rcx
    imul %r15, %rcx
    add %r9, %rcx
    shl $3, %rcx
    mov -24(%rbp), %rdx
    movsd %xmm0, (%rdx,%rcx)
    
    inc %r9
    jmp loop_f_j
    
next_f_i:
    inc %r8
    jmp loop_f_i
    
done_f:
    # Step 3: Compute G = E * F (ni x nl)
    xor %r8, %r8        # i = 0
loop_g_i:
    cmp %r12, %r8
    jge done_g
    
    xor %r9, %r9        # j = 0
loop_g_j:
    cmp %r15, %r9
    jge next_g_i
    
    xorpd %xmm0, %xmm0  # sum = 0
    xor %rax, %rax      # k = 0
loop_g_k:
    cmp %r13, %rax
    jge store_g
    
    # E[i][k] at r10 + (i * nj + k) * 8
    mov %r8, %rcx
    imul %r13, %rcx
    add %rax, %rcx
    shl $3, %rcx
    movsd (%r10,%rcx), %xmm1
    
    # F[k][j] at -24(%rbp) + (k * nl + j) * 8
    mov %rax, %rcx
    imul %r15, %rcx
    add %r9, %rcx
    shl $3, %rcx
    mov -24(%rbp), %rdx
    movsd (%rdx,%rcx), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rax
    jmp loop_g_k
    
store_g:
    mov %r8, %rcx
    imul %r15, %rcx
    add %r9, %rcx
    shl $3, %rcx
    mov -48(%rbp), %rdx
    movsd %xmm0, (%rdx,%rcx)
    
    inc %r9
    jmp loop_g_j
    
next_g_i:
    inc %r8
    jmp loop_g_i
    
done_g:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $64, %rsp
    pop %rbp
    ret
