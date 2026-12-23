.globl gemver
.type gemver, @function
gemver:
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    pushq %r13
    
    # Parameters (System V AMD64 ABI):
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8 = u2
    # r9 = v2
    # [rbp+16] = w
    # [rbp+24] = x
    # [rbp+32] = y
    # [rbp+40] = z
    
    # Step 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorq %r10, %r10
.L1_i:
    cmpq %r10, %rdi
    jle .L1_end
    
    movsd (%rdx, %r10, 8), %xmm2
    movsd (%r8, %r10, 8), %xmm3
    
    xorq %r11, %r11
.L1_j:
    cmpq %r11, %rdi
    jle .L1_j_end
    
    movq %r10, %rax
    imulq %rdi, %rax
    addq %r11, %rax
    
    movsd (%rsi, %rax, 8), %xmm4
    movsd (%rcx, %r11, 8), %xmm5
    movsd (%r9, %r11, 8), %xmm6
    
    mulsd %xmm2, %xmm5
    addsd %xmm5, %xmm4
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm4
    
    movsd %xmm4, (%rsi, %rax, 8)
    
    incq %r11
    jmp .L1_j
.L1_j_end:
    
    incq %r10
    jmp .L1_i
.L1_end:
    
    # Step 2: x[i] += beta * sum_j(A[j*n+i] * y[j])
    movq 24(%rbp), %r10
    movq 32(%rbp), %r11
    
    xorq %r12, %r12
.L2_i:
    cmpq %r12, %rdi
    jle .L2_end
    
    movsd (%r10, %r12, 8), %xmm2
    xorpd %xmm3, %xmm3
    
    xorq %r13, %r13
.L2_j:
    cmpq %r13, %rdi
    jle .L2_j_end
    
    movq %r13, %rax
    imulq %rdi, %rax
    addq %r12, %rax
    
    movsd (%rsi, %rax, 8), %xmm4
    movsd (%r11, %r13, 8), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm3
    
    incq %r13
    jmp .L2_j
.L2_j_end:
    
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r10, %r12, 8)
    
    incq %r12
    jmp .L2_i
.L2_end:
    
    # Step 3: x[i] += z[i]
    movq 24(%rbp), %r10
    movq 40(%rbp), %r11
    
    xorq %r12, %r12
.L3_i:
    cmpq %r12, %rdi
    jle .L3_end
    
    movsd (%r10, %r12, 8), %xmm2
    movsd (%r11, %r12, 8), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r10, %r12, 8)
    
    incq %r12
    jmp .L3_i
.L3_end:
    
    # Step 4: w[i] += alpha * sum_j(A[i*n+j] * x[j])
    movq 16(%rbp), %r10
    movq 24(%rbp), %r11
    
    xorq %r12, %r12
.L4_i:
    cmpq %r12, %rdi
    jle .L4_end
    
    movsd (%r10, %r12, 8), %xmm2
    xorpd %xmm3, %xmm3
    
    xorq %r13, %r13
.L4_j:
    cmpq %r13, %rdi
    jle .L4_j_end
    
    movq %r12, %rax
    imulq %rdi, %rax
    addq %r13, %rax
    
    movsd (%rsi, %rax, 8), %xmm4
    movsd (%r11, %r13, 8), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm3
    
    incq %r13
    jmp .L4_j
.L4_j_end:
    
    mulsd %xmm0, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r10, %r12, 8)
    
    incq %r12
    jmp .L4_i
.L4_end:
    
    popq %r13
    popq %r12
    popq %rbp
    ret
