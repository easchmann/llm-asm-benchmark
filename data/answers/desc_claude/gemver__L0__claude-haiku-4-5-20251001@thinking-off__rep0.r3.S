.globl gemver

gemver:
    push %rbp
    mov %rsp, %rbp
    push %r12
    push %r13
    
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8 = u2
    # r9 = v2
    # 16(%rbp) = w
    # 24(%rbp) = x
    # 32(%rbp) = y
    # 40(%rbp) = z
    
    cmp $0, %rdi
    jle gemver_done
    
    # Phase 1: A = A + u1*v1^T + u2*v2^T
    xor %r10, %r10           # r10 = i
    
gemver_phase1_i:
    cmp %rdi, %r10
    jge gemver_phase2
    
    xor %r11, %r11           # r11 = j
    
gemver_phase1_j:
    cmp %rdi, %r11
    jge gemver_phase1_i_next
    
    # A[i*n + j] = A[i*n + j] + u1[i]*v1[j] + u2[i]*v2[j]
    mov %r10, %rax
    imul %rdi, %rax
    add %r11, %rax           # rax = i*n + j
    
    # Load current A[i*n + j]
    movsd (%rsi,%rax,8), %xmm2
    
    # Load u1[i]
    movsd (%rdx,%r10,8), %xmm3
    
    # Load v1[j]
    movsd (%rcx,%r11,8), %xmm4
    
    # Load u2[i]
    movsd (%r8,%r10,8), %xmm5
    
    # Load v2[j]
    movsd (%r9,%r11,8), %xmm6
    
    # Compute u1[i] * v1[j]
    mulsd %xmm4, %xmm3
    
    # Compute u2[i] * v2[j]
    mulsd %xmm6, %xmm5
    
    # Add to A[i*n + j]
    addsd %xmm3, %xmm2
    addsd %xmm5, %xmm2
    
    movsd %xmm2, (%rsi,%rax,8)
    
    inc %r11
    jmp gemver_phase1_j
    
gemver_phase1_i_next:
    inc %r10
    jmp gemver_phase1_i
    
    # Phase 2: x = x + beta * A^T * y
gemver_phase2:
    mov 16(%rbp), %r12       # r12 = w
    mov 24(%rbp), %r13       # r13 = x
    xor %r10, %r10           # r10 = i
    
gemver_phase2_i:
    cmp %rdi, %r10
    jge gemver_phase3
    
    # Load x[i]
    movsd (%r13,%r10,8), %xmm2
    
    xor %r11, %r11           # r11 = j
    
gemver_phase2_j:
    cmp %rdi, %r11
    jge gemver_phase2_i_next
    
    # x[i] += beta * A[j*n + i] * y[j]
    mov %r11, %rax
    imul %rdi, %rax
    add %r10, %rax           # rax = j*n + i
    
    # Load A[j*n + i]
    movsd (%rsi,%rax,8), %xmm3
    
    # Load y[j]
    mov 32(%rbp), %rax
    movsd (%rax,%r11,8), %xmm4
    
    # Compute beta * A[j*n + i] * y[j]
    mulsd %xmm4, %xmm3
    mulsd %xmm1, %xmm3
    
    addsd %xmm3, %xmm2
    
    inc %r11
    jmp gemver_phase2_j
    
gemver_phase2_i_next:
    movsd %xmm2, (%r13,%r10,8)
    
    inc %r10
    jmp gemver_phase2_i
    
    # Phase 3: x = x + z
gemver_phase3:
    mov 24(%rbp), %r13       # r13 = x
    xor %r10, %r10           # r10 = i
    
gemver_phase3_loop:
    cmp %rdi, %r10
    jge gemver_phase4
    
    movsd (%r13,%r10,8), %xmm2
    mov 40(%rbp), %rax
    movsd (%rax,%r10,8), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r13,%r10,8)
    
    inc %r10
    jmp gemver_phase3_loop
    
    # Phase 4: w = w + alpha * A * x
gemver_phase4:
    mov 16(%rbp), %r12       # r12 = w
    mov 24(%rbp), %r13       # r13 = x
    xor %r10, %r10           # r10 = i
    
gemver_phase4_i:
    cmp %rdi, %r10
    jge gemver_done
    
    # Load w[i]
    movsd (%r12,%r10,8), %xmm2
    
    xor %r11, %r11           # r11 = j
    
gemver_phase4_j:
    cmp %rdi, %r11
    jge gemver_phase4_i_next
    
    # w[i] += alpha * A[i*n + j] * x[j]
    mov %r10, %rax
    imul %rdi, %rax
    add %r11, %rax           # rax = i*n + j
    
    # Load A[i*n + j]
    movsd (%rsi,%rax,8), %xmm3
    
    # Load x[j]
    movsd (%r13,%r11,8), %xmm4
    
    # Compute alpha * A[i*n + j] * x[j]
    mulsd %xmm4, %xmm3
    mulsd %xmm0, %xmm3
    
    addsd %xmm3, %xmm2
    
    inc %r11
    jmp gemver_phase4_j
    
gemver_phase4_i_next:
    movsd %xmm2, (%r12,%r10,8)
    
    inc %r10
    jmp gemver_phase4_i
    
gemver_done:
    pop %r13
    pop %r12
    pop %rbp
    ret
