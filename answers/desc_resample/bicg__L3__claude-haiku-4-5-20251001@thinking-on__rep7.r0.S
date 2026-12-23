.globl bicg
.text
bicg:
    # Arguments (System V AMD64 ABI):
    # rdi = m
    # rsi = n
    # rdx = A (const double*)
    # rcx = s (double*, output)
    # r8 = q (double*, output)
    # r9 = p (const double*)
    # [rbp+16] = r (const double*, 7th argument on stack)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    
    # Load r pointer from stack
    mov 16(%rbp), %r10
    
    # Save m and n in callee-saved registers
    mov %rdi, %r12  # r12 = m
    mov %rsi, %r13  # r13 = n
    
    # First loop: s = A^T * r
    # for i in 0..m-1:
    #   s[i] = sum(A[j*m + i] * r[j] for j in 0..n-1)
    
    xor %rax, %rax  # i = 0
.L_s_loop_i:
    cmp %r12, %rax
    jge .L_s_done
    
    xorpd %xmm0, %xmm0  # s[i] accumulator = 0.0
    
    xor %rbx, %rbx  # j = 0
.L_s_loop_j:
    cmp %r13, %rbx
    jge .L_s_next_i
    
    # Load A[j*m + i]
    mov %rbx, %r11
    imul %r12, %r11      # r11 = j * m
    add %rax, %r11       # r11 = j * m + i
    shl $3, %r11         # r11 = (j * m + i) * 8
    movsd (%rdx, %r11), %xmm1
    
    # Load r[j]
    mov %rbx, %r11
    shl $3, %r11         # r11 = j * 8
    movsd (%r10, %r11), %xmm2
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rbx
    jmp .L_s_loop_j
    
.L_s_next_i:
    # Store s[i]
    mov %rax, %r11
    shl $3, %r11
    movsd %xmm0, (%rcx, %r11)
    
    inc %rax
    jmp .L_s_loop_i
    
.L_s_done:
    # Second loop: q = A * p
    # for j in 0..n-1:
    #   q[j] = sum(A[j*m + i] * p[i] for i in 0..m-1)
    
    xor %rax, %rax  # j = 0
.L_q_loop_j:
    cmp %r13, %rax
    jge .L_q_done
    
    xorpd %xmm0, %xmm0  # q[j] accumulator = 0.0
    
    xor %rbx, %rbx  # i = 0
.L_q_loop_i:
    cmp %r12, %rbx
    jge .L_q_next_j
    
    # Load A[j*m + i]
    mov %rax, %r11
    imul %r12, %r11      # r11 = j * m
    add %rbx, %r11       # r11 = j * m + i
    shl $3, %r11         # r11 = (j * m + i) * 8
    movsd (%rdx, %r11), %xmm1
    
    # Load p[i]
    mov %rbx, %r11
    shl $3, %r11         # r11 = i * 8
    movsd (%r9, %r11), %xmm2
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rbx
    jmp .L_q_loop_i
    
.L_q_next_j:
    # Store q[j]
    mov %rax, %r11
    shl $3, %r11
    movsd %xmm0, (%r8, %r11)
    
    inc %rax
    jmp .L_q_loop_j
    
.L_q_done:
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
