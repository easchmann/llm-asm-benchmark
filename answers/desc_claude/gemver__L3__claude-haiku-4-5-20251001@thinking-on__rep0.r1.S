.globl gemver

gemver:
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8 = u2
    # r9 = v2
    # stack: w, x, y, z (accessed after pushing 5 registers = 40 bytes)
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Load remaining arguments from stack
    movq 48(%rsp), %r10       # w
    movq 56(%rsp), %r11       # x
    movq 64(%rsp), %r12       # y
    movq 72(%rsp), %r13       # z
    
    # Save alpha and beta
    movsd %xmm0, %xmm4        # alpha
    movsd %xmm1, %xmm5        # beta
    
    # Step 1: A = A + u1*v1^T + u2*v2^T
    xorq %r14, %r14            # i = 0
    
.L1:
    cmpq %rdi, %r14
    jge .L2
    
    movsd (%rdx, %r14, 8), %xmm6   # u1[i]
    movsd (%r8, %r14, 8), %xmm7    # u2[i]
    
    xorq %r15, %r15            # j = 0
    
.L1_inner:
    cmpq %rdi, %r15
    jge .L1_next
    
    # A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
    movq %r14, %rax
    imulq %rdi, %rax
    addq %r15, %rax            # offset = i*n + j
    
    movsd (%rsi, %rax, 8), %xmm8  # A[i,j]
    
    movsd (%rcx, %r15, 8), %xmm9   # v1[j]
    movsd (%r9, %r15, 8), %xmm10   # v2[j]
    
    movsd %xmm6, %xmm11
    mulsd %xmm9, %xmm11       # u1[i] * v1[j]
    
    movsd %xmm7, %xmm12
    mulsd %xmm10, %xmm12      # u2[i] * v2[j]
    
    addsd %xmm12, %xmm11
    addsd %xmm11, %xmm8
    
    movsd %xmm8, (%rsi, %rax, 8)
    
    incq %r15
    jmp .L1_inner
    
.L1_next:
    incq %r14
    jmp .L1

.L2:
    # Step 2: x = x + beta*A^T*y + z
    xorq %r14, %r14            # j = 0
    
.L2_loop:
    cmpq %rdi, %r14
    jge .L3
    
    # Compute sum = A^T[j, :] * y[:] = sum_i A[i,j] * y[i]
    xorpd %xmm6, %xmm6        # sum = 0
    xorq %r15, %r15            # i = 0
    
.L2_inner:
    cmpq %rdi, %r15
    jge .L2_end
    
    movq %r15, %rax
    imulq %rdi, %rax
    addq %r14, %rax            # offset = i*n + j
    
    movsd (%rsi, %rax, 8), %xmm7  # A[i,j]
    movsd (%r12, %r15, 8), %xmm8  # y[i]
    
    mulsd %xmm8, %xmm7
    addsd %xmm7, %xmm6
    
    incq %r15
    jmp .L2_inner
    
.L2_end:
    # x[j] += beta * sum + z[j]
    movsd %xmm5, %xmm7        # beta
    mulsd %xmm6, %xmm7        # beta * sum
    
    movsd (%r13, %r14, 8), %xmm8  # z[j]
    addsd %xmm8, %xmm7
    
    movq %r14, %rax
    movsd (%r11, %rax, 8), %xmm8  # x[j]
    addsd %xmm7, %xmm8
    movsd %xmm8, (%r11, %rax, 8)
    
    incq %r14
    jmp .L2_loop

.L3:
    # Step 3: w = w + alpha*A*x
    xorq %r14, %r14            # i = 0
    
.L3_loop:
    cmpq %rdi, %r14
    jge .Ldone
    
    # Compute sum = A[i, :] * x[:] = sum_j A[i,j] * x[j]
    xorpd %xmm6, %xmm6        # sum = 0
    xorq %r15, %r15            # j = 0
    
.L3_inner:
    cmpq %rdi, %r15
    jge .L3_end
    
    movq %r14, %rax
    imulq %rdi, %rax
    addq %r15, %rax            # offset = i*n + j
    
    movsd (%rsi, %rax, 8), %xmm7  # A[i,j]
    movsd (%r11, %r15, 8), %xmm8  # x[j]
    
    mulsd %xmm8, %xmm7
    addsd %xmm7, %xmm6
    
    incq %r15
    jmp .L3_inner
    
.L3_end:
    # w[i] += alpha * sum
    movsd %xmm4, %xmm7        # alpha
    mulsd %xmm6, %xmm7        # alpha * sum
    
    movq %r14, %rax
    movsd (%r10, %rax, 8), %xmm8  # w[i]
    addsd %xmm7, %xmm8
    movsd %xmm8, (%r10, %rax, 8)
    
    incq %r14
    jmp .L3_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
