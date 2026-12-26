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
    # rax = w (from stack)
    # rbx = x (from stack)
    # r10 = y (from stack)
    # r11 = z (from stack)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Get w, x, y, z from stack arguments
    mov 16(%rbp), %rax      # w
    mov 24(%rbp), %rbx      # x
    mov 32(%rbp), %r10      # y
    mov 40(%rbp), %r11      # z
    
    mov %rdi, %r12          # r12 = n
    movsd %xmm0, %xmm8      # xmm8 = alpha
    movsd %xmm1, %xmm9      # xmm9 = beta
    
    # Step 1: A = A + u1*v1^T + u2*v2^T
    # For each i in [0, n):
    #   For each j in [0, n):
    #     A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    
    xor %r13, %r13          # r13 = i
.L1_i_loop:
    cmp %r12, %r13
    jge .L1_done
    
    # Load u1[i] and u2[i]
    mov %r13, %r14
    shl $3, %r14            # r14 = i * 8
    movsd (%rdx, %r14), %xmm2   # xmm2 = u1[i]
    movsd (%r8, %r14), %xmm3    # xmm3 = u2[i]
    
    xor %r14, %r14          # r14 = j
.L1_j_loop:
    cmp %r12, %r14
    jge .L1_i_next
    
    # Compute index for A[i*n+j]
    mov %r13, %r15
    imul %r12, %r15
    add %r14, %r15
    shl $3, %r15            # r15 = (i*n+j) * 8
    
    # Load A[i*n+j]
    movsd (%rsi, %r15), %xmm4
    
    # Load v1[j] and v2[j]
    mov %r14, %r15
    shl $3, %r15            # r15 = j * 8
    movsd (%rcx, %r15), %xmm5   # xmm5 = v1[j]
    movsd (%r9, %r15), %xmm6    # xmm6 = v2[j]
    
    # A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    mulsd %xmm2, %xmm5
    mulsd %xmm3, %xmm6
    addsd %xmm5, %xmm4
    addsd %xmm6, %xmm4
    
    # Store back
    mov %r13, %r15
    imul %r12, %r15
    add %r14, %r15
    shl $3, %r15
    movsd %xmm4, (%rsi, %r15)
    
    inc %r14
    jmp .L1_j_loop
    
.L1_i_next:
    inc %r13
    jmp .L1_i_loop
    
.L1_done:
    # Step 2: x = x + beta*A^T*y + z
    # For each i in [0, n):
    #   sum = 0.0
    #   For each j in [0, n):
    #     sum += A[j*n+i] * y[j]
    #   x[i] += beta * sum + z[i]
    
    xor %r13, %r13          # r13 = i
.L2_i_loop:
    cmp %r12, %r13
    jge .L2_done
    
    # Load x[i]
    mov %r13, %r14
    shl $3, %r14
    movsd (%rbx, %r14), %xmm4   # xmm4 = x[i]
    
    # Compute sum = sum(A[j*n+i] * y[j])
    pxor %xmm5, %xmm5       # xmm5 = 0.0
    
    xor %r14, %r14          # r14 = j
.L2_j_loop:
    cmp %r12, %r14
    jge .L2_j_done
    
    # A[j*n+i]
    mov %r14, %r15
    imul %r12, %r15
    add %r13, %r15
    shl $3, %r15
    movsd (%rsi, %r15), %xmm6
    
    # y[j]
    mov %r14, %r15
    shl $3, %r15
    movsd (%r10, %r15), %xmm7
    
    # sum += A[j*n+i] * y[j]
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    
    inc %r14
    jmp .L2_j_loop
    
.L2_j_done:
    # x[i] += beta * sum + z[i]
    mulsd %xmm9, %xmm5
    mov %r13, %r14
    shl $3, %r14
    movsd (%r11, %r14), %xmm6   # xmm6 = z[i]
    addsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm4, (%rbx, %r14)
    
    inc %r13
    jmp .L2_i_loop
    
.L2_done:
    # Step 3: w = w + alpha*A*x
    # For each i in [0, n):
    #   sum = 0.0
    #   For each j in [0, n):
    #     sum += A[i*n+j] * x[j]
    #   w[i] += alpha * sum
    
    xor %r13, %r13          # r13 = i
.L3_i_loop:
    cmp %r12, %r13
    jge .L3_done
    
    # Load w[i]
    mov %r13, %r14
    shl $3, %r14
    movsd (%rax, %r14), %xmm4   # xmm4 = w[i]
    
    # Compute sum = sum(A[i*n+j] * x[j])
    pxor %xmm5, %xmm5       # xmm5 = 0.0
    
    xor %r14, %r14          # r14 = j
.L3_j_loop:
    cmp %r12, %r14
    jge .L3_j_done
    
    # A[i*n+j]
    mov %r13, %r15
    imul %r12, %r15
    add %r14, %r15
    shl $3, %r15
    movsd (%rsi, %r15), %xmm6
    
    # x[j]
    mov %r14, %r15
    shl $3, %r15
    movsd (%rbx, %r15), %xmm7
    
    # sum += A[i*n+j] * x[j]
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    
    inc %r14
    jmp .L3_j_loop
    
.L3_j_done:
    # w[i] += alpha * sum
    mulsd %xmm8, %xmm5
    addsd %xmm5, %xmm4
    mov %r13, %r14
    shl $3, %r14
    movsd %xmm4, (%rax, %r14)
    
    inc %r13
    jmp .L3_i_loop
    
.L3_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
