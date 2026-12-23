.globl gemver
.type gemver, @function
gemver:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Load stack arguments
    mov 16(%rbp), %rbx   # w
    mov 24(%rbp), %r12   # x
    mov 32(%rbp), %r13   # y
    mov 40(%rbp), %r14   # z
    mov %rdi, %r10       # n
    
    # STEP 1: A += u1*v1^T + u2*v2^T
    xor %r15, %r15       # i = 0
.L1_i:
    cmp %r10, %r15
    jge .L2_start
    
    movsd (%rdx, %r15, 8), %xmm2  # u1[i]
    movsd (%r8, %r15, 8), %xmm3   # u2[i]
    
    xor %r11, %r11       # j = 0
.L1_j:
    cmp %r10, %r11
    jge .L1_i_next
    
    # Compute offset i*n+j
    mov %r15, %rax
    imul %r10, %rax
    add %r11, %rax
    
    movsd (%rsi, %rax, 8), %xmm4      # A[i*n+j]
    movsd (%rcx, %r11, 8), %xmm5      # v1[j]
    movsd (%r9, %r11, 8), %xmm6       # v2[j]
    
    # A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm4
    
    movsd %xmm3, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm4
    
    movsd %xmm4, (%rsi, %rax, 8)
    
    inc %r11
    jmp .L1_j
    
.L1_i_next:
    inc %r15
    jmp .L1_i
    
    # STEP 2: x = x + beta * A^T * y + z
.L2_start:
    xor %r11, %r11       # j = 0
.L2_j:
    cmp %r10, %r11
    jge .L3_start
    
    xorpd %xmm4, %xmm4   # sum = 0
    xor %r15, %r15       # i = 0
    
.L2_i:
    cmp %r10, %r15
    jge .L2_j_update
    
    # Compute offset i*n+j
    mov %r15, %rax
    imul %r10, %rax
    add %r11, %rax
    
    movsd (%rsi, %rax, 8), %xmm5  # A[i*n+j]
    movsd (%r13, %r15, 8), %xmm6  # y[i]
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4            # sum += A[i*n+j]*y[i]
    
    inc %r15
    jmp .L2_i
    
.L2_j_update:
    # x[j] += beta*sum + z[j]
    movsd %xmm4, %xmm5
    mulsd %xmm1, %xmm5            # xmm5 = beta*sum
    movsd (%r14, %r11, 8), %xmm6  # z[j]
    addsd %xmm6, %xmm5
    movsd (%r12, %r11, 8), %xmm6  # x[j]
    addsd %xmm5, %xmm6
    movsd %xmm6, (%r12, %r11, 8)
    
    inc %r11
    jmp .L2_j
    
    # STEP 3: w = w + alpha * A * x
.L3_start:
    xor %r15, %r15       # i = 0
.L3_i:
    cmp %r10, %r15
    jge .L_done
    
    xorpd %xmm4, %xmm4   # sum = 0
    xor %r11, %r11       # j = 0
    
.L3_j:
    cmp %r10, %r11
    jge .L3_i_update
    
    # Compute offset i*n+j
    mov %r15, %rax
    imul %r10, %rax
    add %r11, %rax
    
    movsd (%rsi, %rax, 8), %xmm5  # A[i*n+j]
    movsd (%r12, %r11, 8), %xmm6  # x[j]
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4            # sum += A[i*n+j]*x[j]
    
    inc %r11
    jmp .L3_j
    
.L3_i_update:
    # w[i] += alpha*sum
    movsd %xmm4, %xmm5
    mulsd %xmm0, %xmm5            # xmm5 = alpha*sum
    movsd (%rbx, %r15, 8), %xmm6  # w[i]
    addsd %xmm5, %xmm6
    movsd %xmm6, (%rbx, %r15, 8)
    
    inc %r15
    jmp .L3_i
    
.L_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
