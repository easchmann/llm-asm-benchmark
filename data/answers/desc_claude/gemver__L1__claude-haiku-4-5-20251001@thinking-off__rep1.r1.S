.globl gemver
.text
gemver:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8 = u2
    # r9 = v2
    # rsp+8 = w
    # rsp+16 = x
    # rsp+24 = y
    # rsp+32 = z
    
    push %rbp
    mov %rsp, %rbp
    sub $80, %rsp
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments on stack for later use
    movsd %xmm0, -8(%rbp)      # alpha
    movsd %xmm1, -16(%rbp)     # beta
    mov %rdi, -24(%rbp)        # n
    mov %rsi, -32(%rbp)        # A
    mov %rdx, -40(%rbp)        # u1
    mov %rcx, -48(%rbp)        # v1
    mov %r8, -56(%rbp)         # u2
    mov %r9, -64(%rbp)         # v2
    
    # Stack arguments are at rbp+16 (after return addr and saved rbp)
    mov 16(%rbp), %rax
    mov %rax, -72(%rbp)        # w
    mov 24(%rbp), %rax
    mov %rax, -80(%rbp)        # x
    mov 32(%rbp), %r12         # y (in r12)
    mov 40(%rbp), %r13         # z (in r13)
    
    mov %rdi, %r14             # r14 = n
    mov %rsi, %r15             # r15 = A
    
    # Phase 1: Update A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    xor %r10, %r10             # i = 0
    
.phase1_loop_i:
    cmp %r14, %r10
    jge .phase1_done
    
    # Load u1[i] and u2[i]
    mov -40(%rbp), %rax        # u1
    movsd (%rax, %r10, 8), %xmm2  # u1[i]
    mov -56(%rbp), %rax        # u2
    movsd (%rax, %r10, 8), %xmm3  # u2[i]
    
    xor %r11, %r11             # j = 0
    
.phase1_loop_j:
    cmp %r14, %r11
    jge .phase1_next_i
    
    # Load A[i][j] = A[i*n + j]
    mov -32(%rbp), %rax        # A
    mov %r10, %rbx
    imul %r14, %rbx
    add %r11, %rbx
    movsd (%rax, %rbx, 8), %xmm4
    
    # Load v1[j] and v2[j]
    mov -48(%rbp), %rax        # v1
    movsd (%rax, %r11, 8), %xmm5  # v1[j]
    mov -64(%rbp), %rax        # v2
    movsd (%rax, %r11, 8), %xmm6  # v2[j]
    
    # A[i][j] += u1[i]*v1[j]
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm4
    
    # A[i][j] += u2[i]*v2[j]
    movsd %xmm3, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm4
    
    # Store A[i][j]
    mov -32(%rbp), %rax        # A
    mov %r10, %rbx
    imul %r14, %rbx
    add %r11, %rbx
    movsd %xmm4, (%rax, %rbx, 8)
    
    inc %r11
    jmp .phase1_loop_j
    
.phase1_next_i:
    inc %r10
    jmp .phase1_loop_i
    
.phase1_done:
    
    # Phase 2: x[i] += beta * sum_j(A[j][i] * y[j])
    xor %r10, %r10             # i = 0
    movsd -16(%rbp), %xmm1     # beta
    
.phase2_loop_i:
    cmp %r14, %r10
    jge .phase2_done
    
    pxor %xmm7, %xmm7          # sum = 0.0
    xor %r11, %r11             # j = 0
    
.phase2_loop_j:
    cmp %r14, %r11
    jge .phase2_sum_done
    
    # Load A[j][i] = A[j*n + i]
    mov -32(%rbp), %rax        # A
    mov %r11, %rbx
    imul %r14, %rbx
    add %r10, %rbx
    movsd (%rax, %rbx, 8), %xmm4
    
    # Load y[j]
    movsd (%r12, %r11, 8), %xmm5
    
    # sum += A[j][i] * y[j]
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm7
    
    inc %r11
    jmp .phase2_loop_j
    
.phase2_sum_done:
    # x[i] += beta * sum
    mov -80(%rbp), %rax        # x
    movsd (%rax, %r10, 8), %xmm4
    mulsd %xmm1, %xmm7
    addsd %xmm7, %xmm4
    movsd %xmm4, (%rax, %r10, 8)
    
    inc %r10
    jmp .phase2_loop_i
    
.phase2_done:
    
    # Phase 3: x[i] += z[i]
    xor %r10, %r10             # i = 0
    
.phase3_loop:
    cmp %r14, %r10
    jge .phase3_done
    
    mov -80(%rbp), %rax        # x
    movsd (%rax, %r10, 8), %xmm4
    movsd (%r13, %r10, 8), %xmm5  # z[i]
    addsd %xmm5, %xmm4
    movsd %xmm4, (%rax, %r10, 8)
    
    inc %r10
    jmp .phase3_loop
    
.phase3_done:
    
    # Phase 4: w[i] += alpha * sum_j(A[i][j] * x[j])
    xor %r10, %r10             # i = 0
    movsd -8(%rbp), %xmm0      # alpha
    
.phase4_loop_i:
    cmp %r14, %r10
    jge .phase4_done
    
    pxor %xmm7, %xmm7          # sum = 0.0
    xor %r11, %r11             # j = 0
    
.phase4_loop_j:
    cmp %r14, %r11
    jge .phase4_sum_done
    
    # Load A[i][j] = A[i*n + j]
    mov -32(%rbp), %rax        # A
    mov %r10, %rbx
    imul %r14, %rbx
    add %r11, %rbx
    movsd (%rax, %rbx, 8), %xmm4
    
    # Load x[j]
    mov -80(%rbp), %rax        # x
    movsd (%rax, %r11, 8), %xmm5
    
    # sum += A[i][j] * x[j]
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm7
    
    inc %r11
    jmp .phase4_loop_j
    
.phase4_sum_done:
    # w[i] += alpha * sum
    mov -72(%rbp), %rax        # w
    movsd (%rax, %r10, 8), %xmm4
    mulsd %xmm0, %xmm7
    addsd %xmm7, %xmm4
    movsd %xmm4, (%rax, %r10, 8)
    
    inc %r10
    jmp .phase4_loop_i
    
.phase4_done:
    
    # Restore registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
    mov %rbp, %rsp
    pop %rbp
    ret
