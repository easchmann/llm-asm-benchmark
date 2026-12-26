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
    # [rsp+8] = A
    # [rsp+16] = B
    # [rsp+24] = F
    # [rsp+32] = C
    # [rsp+40] = D
    # [rsp+48] = G
    
    push %rbp
    mov %rsp, %rbp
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
    
    mov 8(%rbp), %rax   # A
    push %rax           # Save A on stack at -56(%rbp)
    
    mov 16(%rbp), %rax  # B
    push %rax           # Save B on stack at -64(%rbp)
    
    mov 24(%rbp), %rax  # F
    push %rax           # Save F on stack at -72(%rbp)
    
    mov 32(%rbp), %rax  # C
    push %rax           # Save C on stack at -80(%rbp)
    
    mov 40(%rbp), %rax  # D
    push %rax           # Save D on stack at -88(%rbp)
    
    mov 48(%rbp), %rax  # G
    push %rax           # Save G on stack at -96(%rbp)
    
    # Step 1: Compute E = A * B (ni x nj)
    # E is already in r9
    xor %r8, %r8        # i = 0
loop_e_i:
    cmp %r12, %r8
    jge done_e
    
    xor %r10, %r10      # j = 0
loop_e_j:
    cmp %r13, %r10
    jge next_e_i
    
    xorpd %xmm0, %xmm0  # sum = 0
    xor %r11, %r11      # k = 0
loop_e_k:
    cmp %r14, %r11
    jge store_e
    
    # A[i][k] at r9 + (i * nk + k) * 8
    mov %r8, %rax
    imul %r14, %rax
    add %r11, %rax
    imul $8, %rax
    mov -56(%rbp), %rcx
    movsd (%rcx,%rax), %xmm1
    
    # B[k][j] at -64(%rbp) + (k * nj + j) * 8
    mov %r11, %rax
    imul %r13, %rax
    add %r10, %rax
    imul $8, %rax
    mov -64(%rbp), %rcx
    movsd (%rcx,%rax), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r11
    jmp loop_e_k
    
store_e:
    mov %r8, %rax
    imul %r13, %rax
    add %r10, %rax
    imul $8, %rax
    movsd %xmm0, (%r9,%rax)
    
    inc %r10
    jmp loop_e_j
    
next_e_i:
    inc %r8
    jmp loop_e_i
    
done_e:
    # Step 2: Compute F = C * D (nj x nl)
    mov -72(%rbp), %r10 # F pointer
    xor %r8, %r8        # i = 0
loop_f_i:
    cmp %r13, %r8
    jge done_f
    
    xor %r10, %r10      # j = 0
loop_f_j:
    cmp %r15, %r10
    jge next_f_i
    
    xorpd %xmm0, %xmm0  # sum = 0
    xor %r11, %r11      # k = 0
loop_f_k:
    cmp %rbx, %r11
    jge store_f
    
    # C[i][k] at -80(%rbp) + (i * nm + k) * 8
    mov %r8, %rax
    imul %rbx, %rax
    add %r11, %rax
    imul $8, %rax
    mov -80(%rbp), %rcx
    movsd (%rcx,%rax), %xmm1
    
    # D[k][j] at -88(%rbp) + (k * nl + j) * 8
    mov %r11, %rax
    imul %r15, %rax
    add %r10, %rax
    imul $8, %rax
    mov -88(%rbp), %rcx
    movsd (%rcx,%rax), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r11
    jmp loop_f_k
    
store_f:
    mov %r8, %rax
    imul %r15, %rax
    add %r10, %rax
    imul $8, %rax
    mov -72(%rbp), %rcx
    movsd %xmm0, (%rcx,%rax)
    
    inc %r10
    jmp loop_f_j
    
next_f_i:
    inc %r8
    jmp loop_f_i
    
done_f:
    # Step 3: Compute G = E * F (ni x nl)
    mov -96(%rbp), %r10 # G pointer
    xor %r8, %r8        # i = 0
loop_g_i:
    cmp %r12, %r8
    jge done_g
    
    xor %r10, %r10      # j = 0
loop_g_j:
    cmp %r15, %r10
    jge next_g_i
    
    xorpd %xmm0, %xmm0  # sum = 0
    xor %r11, %r11      # k = 0
loop_g_k:
    cmp %r13, %r11
    jge store_g
    
    # E[i][k] at r9 + (i * nj + k) * 8
    mov %r8, %rax
    imul %r13, %rax
    add %r11, %rax
    imul $8, %rax
    movsd (%r9,%rax), %xmm1
    
    # F[k][j] at -72(%rbp) + (k * nl + j) * 8
    mov %r11, %rax
    imul %r15, %rax
    add %r10, %rax
    imul $8, %rax
    mov -72(%rbp), %rcx
    movsd (%rcx,%rax), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r11
    jmp loop_g_k
    
store_g:
    mov %r8, %rax
    imul %r15, %rax
    add %r10, %rax
    imul $8, %rax
    mov -96(%rbp), %rcx
    movsd %xmm0, (%rcx,%rax)
    
    inc %r10
    jmp loop_g_j
    
next_g_i:
    inc %r8
    jmp loop_g_i
    
done_g:
    add $48, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
