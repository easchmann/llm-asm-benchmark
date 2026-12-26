.globl gemver
gemver:
    pushq %rbp
    movq %rsp, %rbp
    
    pushq %r15
    pushq %r14
    pushq %r13
    pushq %r12
    pushq %rbx
    
    # Set up registers
    movq %rdi, %r10        # r10 = n
    movq %rsi, %r15        # r15 = A
    movq %rdx, %rbx        # rbx = u1
    # rcx = v1 (already set)
    # r8 = u2 (already set)
    # r9 = v2 (already set)
    movq 16(%rbp), %r11    # r11 = w
    movq 24(%rbp), %r12    # r12 = x
    movq 32(%rbp), %r13    # r13 = y
    movq 40(%rbp), %r14    # r14 = z
    
    # Step 1: Update A by adding outer products
    # A[i,j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorq %rdi, %rdi        # rdi = i
.L1_i:
    cmp %r10, %rdi
    jge .L1_done
    
    movsd (%rbx,%rdi,8), %xmm4    # xmm4 = u1[i]
    movsd (%r8,%rdi,8), %xmm5     # xmm5 = u2[i]
    xorq %rsi, %rsi        # rsi = j
    
.L1_j:
    cmp %r10, %rsi
    jge .L1_next_i
    
    movq %rdi, %rdx
    imulq %r10, %rdx
    addq %rsi, %rdx        # rdx = i*n + j
    
    movsd (%rcx,%rsi,8), %xmm2    # xmm2 = v1[j]
    movsd (%r9,%rsi,8), %xmm3     # xmm3 = v2[j]
    
    movsd %xmm4, %xmm6
    mulsd %xmm2, %xmm6            # xmm6 = u1[i] * v1[j]
    
    movsd %xmm5, %xmm7
    mulsd %xmm3, %xmm7            # xmm7 = u2[i] * v2[j]
    
    addsd %xmm7, %xmm6            # xmm6 = u1[i]*v1[j] + u2[i]*v2[j]
    addsd (%r15,%rdx,8), %xmm6    # xmm6 += A[i*n+j]
    movsd %xmm6, (%r15,%rdx,8)
    
    incq %rsi
    jmp .L1_j
    
.L1_next_i:
    incq %rdi
    jmp .L1_i
    
.L1_done:
    # Step 2: Update x
    # x[i] = x[i] + beta * sum_j(A[j*n+i] * y[j]) + z[i]
    xorq %rdi, %rdi        # rdi = i
    
.L2_i:
    cmp %r10, %rdi
    jge .L2_done
    
    xorps %xmm3, %xmm3     # xmm3 = sum = 0.0
    xorq %rsi, %rsi        # rsi = j
    
.L2_j:
    cmp %r10, %rsi
    jge .L2_accum
    
    movq %rsi, %rdx
    imulq %r10, %rdx
    addq %rdi, %rdx        # rdx = j*n + i
    
    movsd (%r15,%rdx,8), %xmm4    # xmm4 = A[j*n+i]
    movsd (%r13,%rsi,8), %xmm5    # xmm5 = y[j]
    
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    incq %rsi
    jmp .L2_j
    
.L2_accum:
    mulsd %xmm1, %xmm3            # xmm3 = beta * sum
    addsd (%r14,%rdi,8), %xmm3    # xmm3 += z[i]
    addsd (%r12,%rdi,8), %xmm3    # xmm3 += x[i]
    movsd %xmm3, (%r12,%rdi,8)
    
    incq %rdi
    jmp .L2_i
    
.L2_done:
    # Step 3: Update w
    # w[i] = w[i] + alpha * sum_j(A[i*n+j] * x[j])
    xorq %rdi, %rdi        # rdi = i
    
.L3_i:
    cmp %r10, %rdi
    jge .L3_done
    
    xorps %xmm3, %xmm3     # xmm3 = sum = 0.0
    xorq %rsi, %rsi        # rsi = j
    
.L3_j:
    cmp %r10, %rsi
    jge .L3_accum
    
    movq %rdi, %rdx
    imulq %r10, %rdx
    addq %rsi, %rdx        # rdx = i*n + j
    
    movsd (%r15,%rdx,8), %xmm4    # xmm4 = A[i*n+j]
    movsd (%r12,%rsi,8), %xmm5    # xmm5 = x[j]
    
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    incq %rsi
    jmp .L3_j
    
.L3_accum:
    mulsd %xmm0, %xmm3            # xmm3 = alpha * sum
    addsd (%r11,%rdi,8), %xmm3    # xmm3 += w[i]
    movsd %xmm3, (%r11,%rdi,8)
    
    incq %rdi
    jmp .L3_i
    
.L3_done:
    popq %rbx
    popq %r12
    popq %r13
    popq %r14
    popq %r15
    movq %rbp, %rsp
    popq %rbp
    retq
