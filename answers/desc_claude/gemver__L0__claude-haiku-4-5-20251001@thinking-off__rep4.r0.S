.globl gemver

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
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov 8(%rbp), %r10        # w
    mov 16(%rbp), %r11       # x
    mov 24(%rbp), %r12       # y
    mov 32(%rbp), %r13       # z
    
    # Save alpha and beta
    movsd %xmm0, -8(%rbp)
    movsd %xmm1, -16(%rbp)
    
    # First loop: A[i*n+j] = A[i*n+j] + u1[i]*v1[j] + u2[i]*v2[j]
    xor %r14, %r14          # i = 0
.L1_outer:
    cmp %rdi, %r14
    jge .L1_done
    
    xor %r15, %r15          # j = 0
.L1_inner:
    cmp %rdi, %r15
    jge .L1_inner_done
    
    # Calculate index: i*n + j
    mov %r14, %rax
    imul %rdi, %rax
    add %r15, %rax
    
    # Load A[i*n+j]
    movsd (%rsi, %rax, 8), %xmm2
    
    # Load u1[i]
    movsd (%rdx, %r14, 8), %xmm3
    # Load v1[j]
    movsd (%rcx, %r15, 8), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    # Load u2[i]
    movsd (%r8, %r14, 8), %xmm3
    # Load v2[j]
    movsd (%r9, %r15, 8), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    # Store A[i*n+j]
    movsd %xmm2, (%rsi, %rax, 8)
    
    inc %r15
    jmp .L1_inner
    
.L1_inner_done:
    inc %r14
    jmp .L1_outer
    
.L1_done:
    # Second loop: x[i] = x[i] + beta * A[j*n+i] * y[j]
    xor %r14, %r14          # i = 0
.L2_outer:
    cmp %rdi, %r14
    jge .L2_done
    
    xor %r15, %r15          # j = 0
.L2_inner:
    cmp %rdi, %r15
    jge .L2_inner_done
    
    # Calculate index: j*n + i
    mov %r15, %rax
    imul %rdi, %rax
    add %r14, %rax
    
    # Load beta
    movsd -16(%rbp), %xmm2
    
    # Load A[j*n+i]
    movsd (%rsi, %rax, 8), %xmm3
    mulsd %xmm2, %xmm3
    
    # Load y[j]
    movsd (%r12, %r15, 8), %xmm4
    mulsd %xmm3, %xmm4
    
    # Load x[i] and add
    movsd (%r11, %r14, 8), %xmm2
    addsd %xmm4, %xmm2
    
    # Store x[i]
    movsd %xmm2, (%r11, %r14, 8)
    
    inc %r15
    jmp .L2_inner
    
.L2_inner_done:
    inc %r14
    jmp .L2_outer
    
.L2_done:
    # Third loop: x[i] = x[i] + z[i]
    xor %r14, %r14          # i = 0
.L3_loop:
    cmp %rdi, %r14
    jge .L3_done
    
    movsd (%r11, %r14, 8), %xmm2
    movsd (%r13, %r14, 8), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r11, %r14, 8)
    
    inc %r14
    jmp .L3_loop
    
.L3_done:
    # Fourth loop: w[i] = w[i] + alpha * A[i*n+j] * x[j]
    xor %r14, %r14          # i = 0
.L4_outer:
    cmp %rdi, %r14
    jge .L4_done
    
    xor %r15, %r15          # j = 0
.L4_inner:
    cmp %rdi, %r15
    jge .L4_inner_done
    
    # Calculate index: i*n + j
    mov %r14, %rax
    imul %rdi, %rax
    add %r15, %rax
    
    # Load alpha
    movsd -8(%rbp), %xmm2
    
    # Load A[i*n+j]
    movsd (%rsi, %rax, 8), %xmm3
    mulsd %xmm2, %xmm3
    
    # Load x[j]
    movsd (%r11, %r15, 8), %xmm4
    mulsd %xmm3, %xmm4
    
    # Load w[i] and add
    movsd (%r10, %r14, 8), %xmm2
    addsd %xmm4, %xmm2
    
    # Store w[i]
    movsd %xmm2, (%r10, %r14, 8)
    
    inc %r15
    jmp .L4_inner
    
.L4_inner_done:
    inc %r14
    jmp .L4_outer
    
.L4_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
