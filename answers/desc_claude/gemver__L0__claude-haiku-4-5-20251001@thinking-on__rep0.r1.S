.globl gemver
.type gemver, @function
gemver:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $16, %rsp
    
    # Save alpha and beta on stack
    movsd %xmm0, (%rsp)         # alpha
    movsd %xmm1, 8(%rsp)        # beta
    
    # Parameter mapping (corrected):
    # rdi = n, rdx = A, rcx = u1, r8 = v1, r9 = u2
    # 16(%rbp) = v2, 24(%rbp) = w, 32(%rbp) = x, 40(%rbp) = y, 48(%rbp) = z
    
    movq %rdi, %r12             # r12 = n
    movq %rdx, %r13             # r13 = A
    
    # ===== Loop 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j] =====
    xorq %rsi, %rsi             # i = 0
loop1_i:
    cmpq %r12, %rsi
    jge loop1_end
    
    movsd (%rcx, %rsi, 8), %xmm0    # xmm0 = u1[i]
    movsd (%r9, %rsi, 8), %xmm1     # xmm1 = u2[i]
    movq 16(%rbp), %r11             # r11 = v2
    
    xorq %rax, %rax             # j = 0
loop1_j:
    cmpq %r12, %rax
    jge loop1_j_end
    
    movsd (%r8, %rax, 8), %xmm2     # xmm2 = v1[j]
    movsd (%r11, %rax, 8), %xmm3    # xmm3 = v2[j]
    
    mulsd %xmm0, %xmm2              # xmm2 = u1[i] * v1[j]
    mulsd %xmm1, %xmm3              # xmm3 = u2[i] * v2[j]
    addsd %xmm3, %xmm2              # xmm2 = u1[i]*v1[j] + u2[i]*v2[j]
    
    movq %rsi, %r10
    imulq %r12, %r10
    addq %rax, %r10
    
    addsd (%r13, %r10, 8), %xmm2
    movsd %xmm2, (%r13, %r10, 8)
    
    incq %rax
    jmp loop1_j
loop1_j_end:
    incq %rsi
    jmp loop1_i
loop1_end:
    
    # ===== Loop 2: x[i] += beta * sum(A[j*n+i] * y[j]) =====
    xorq %rsi, %rsi             # i = 0
    movq 32(%rbp), %r10         # r10 = x
    movq 40(%rbp), %r11         # r11 = y
    movsd 8(%rsp), %xmm6        # xmm6 = beta
    
loop2_i:
    cmpq %r12, %rsi
    jge loop2_end
    
    movsd (%r10, %rsi, 8), %xmm0    # xmm0 = x[i]
    xorpd %xmm1, %xmm1              # xmm1 = 0.0
    
    xorq %rax, %rax             # j = 0
loop2_j:
    cmpq %r12, %rax
    jge loop2_j_end
    
    movq %rax, %rcx
    imulq %r12, %rcx
    addq %rsi, %rcx
    
    movsd (%r13, %rcx, 8), %xmm2    # xmm2 = A[j*n + i]
    movsd (%r11, %rax, 8), %xmm3    # xmm3 = y[j]
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    incq %rax
    jmp loop2_j
loop2_j_end:
    
    mulsd %xmm6, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r10, %rsi, 8)
    
    incq %rsi
    jmp loop2_i
loop2_end:
    
    # ===== Loop 3: x[i] += z[i] =====
    xorq %rsi, %rsi
    movq 48(%rbp), %r11         # r11 = z
    
loop3_i:
    cmpq %r12, %rsi
    jge loop3_end
    
    movsd (%r10, %rsi, 8), %xmm0
    addsd (%r11, %rsi, 8), %xmm0
    movsd %xmm0, (%r10, %rsi, 8)
    
    incq %rsi
    jmp loop3_i
loop3_end:
    
    # ===== Loop 4: w[i] += alpha * sum(A[i*n+j] * x[j]) =====
    xorq %rsi, %rsi
    movq 24(%rbp), %rbx         # rbx = w
    movsd (%rsp), %xmm5         # xmm5 = alpha
    
loop4_i:
    cmpq %r12, %rsi
    jge loop4_end
    
    movsd (%rbx, %rsi, 8), %xmm0    # xmm0 = w[i]
    xorpd %xmm1, %xmm1              # xmm1 = 0.0
    
    xorq %rax, %rax             # j = 0
loop4_j:
    cmpq %r12, %rax
    jge loop4_j_end
    
    movq %rsi, %rcx
    imulq %r12, %rcx
    addq %rax, %rcx
    
    movsd (%r13, %rcx, 8), %xmm2    # xmm2 = A[i*n + j]
    movsd (%r10, %rax, 8), %xmm3    # xmm3 = x[j]
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    incq %rax
    jmp loop4_j
loop4_j_end:
    
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rbx, %rsi, 8)
    
    incq %rsi
    jmp loop4_i
loop4_end:
    
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
