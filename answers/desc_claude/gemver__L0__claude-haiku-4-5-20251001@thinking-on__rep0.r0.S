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
    
    # Setup register aliases for parameters
    movq %rdi, %r12             # r12 = n
    movq %rcx, %r13             # r13 = A
    movq %r8, %r14              # r14 = u1
    movq %r9, %r15              # r15 = v1
    
    # Load remaining pointers from stack frame
    movq 16(%rbp), %r8          # r8 = u2
    movq 24(%rbp), %r9          # r9 = v2
    movq 32(%rbp), %rbx         # rbx = w
    
    # ===== Loop 1: Update A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j] =====
    xorq %rcx, %rcx             # i = 0
loop1_i:
    cmpq %r12, %rcx
    jge loop1_end
    
    movsd (%r14, %rcx, 8), %xmm0    # xmm0 = u1[i]
    movsd (%r8, %rcx, 8), %xmm1     # xmm1 = u2[i]
    
    xorq %rdx, %rdx             # j = 0
loop1_j:
    cmpq %r12, %rdx
    jge loop1_j_end
    
    movsd (%r15, %rdx, 8), %xmm2    # xmm2 = v1[j]
    movsd (%r9, %rdx, 8), %xmm3     # xmm3 = v2[j]
    
    mulsd %xmm0, %xmm2              # xmm2 = u1[i] * v1[j]
    mulsd %xmm1, %xmm3              # xmm3 = u2[i] * v2[j]
    addsd %xmm3, %xmm2              # xmm2 = u1[i]*v1[j] + u2[i]*v2[j]
    
    # Calculate A[i*n + j] index
    movq %rcx, %rax
    imulq %r12, %rax
    addq %rdx, %rax
    
    movsd (%r13, %rax, 8), %xmm4
    addsd %xmm2, %xmm4
    movsd %xmm4, (%r13, %rax, 8)
    
    incq %rdx
    jmp loop1_j
loop1_j_end:
    incq %rcx
    jmp loop1_i
loop1_end:
    
    # ===== Loop 2: Update x[i] += beta * sum(A[j*n+i] * y[j]) =====
    xorq %rcx, %rcx             # i = 0
    movq 40(%rbp), %rax         # rax = x
    movq 48(%rbp), %r10         # r10 = y
    movsd 8(%rsp), %xmm6        # xmm6 = beta
loop2_i:
    cmpq %r12, %rcx
    jge loop2_end
    
    movsd (%rax, %rcx, 8), %xmm0    # xmm0 = x[i]
    xorpd %xmm1, %xmm1              # xmm1 = 0.0 (accumulator)
    
    xorq %rdx, %rdx             # j = 0
loop2_j:
    cmpq %r12, %rdx
    jge loop2_j_end
    
    # Calculate A[j*n + i] index
    movq %rdx, %r11
    imulq %r12, %r11
    addq %rcx, %r11
    
    movsd (%r13, %r11, 8), %xmm2    # xmm2 = A[j*n + i]
    movsd (%r10, %rdx, 8), %xmm3    # xmm3 = y[j]
    mulsd %xmm3, %xmm2              # xmm2 = A[j*n + i] * y[j]
    addsd %xmm2, %xmm1              # xmm1 += product
    
    incq %rdx
    jmp loop2_j
loop2_j_end:
    
    mulsd %xmm6, %xmm1              # xmm1 = beta * sum
    addsd %xmm1, %xmm0              # xmm0 = x[i] + beta*sum
    movsd %xmm0, (%rax, %rcx, 8)
    
    incq %rcx
    jmp loop2_i
loop2_end:
    
    # ===== Loop 3: Add z to x =====
    xorq %rcx, %rcx             # i = 0
    movq 40(%rbp), %rax         # rax = x
    movq 56(%rbp), %r10         # r10 = z
loop3_i:
    cmpq %r12, %rcx
    jge loop3_end
    
    movsd (%rax, %rcx, 8), %xmm0
    movsd (%r10, %rcx, 8), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rax, %rcx, 8)
    
    incq %rcx
    jmp loop3_i
loop3_end:
    
    # ===== Loop 4: Update w[i] += alpha * sum(A[i*n+j] * x[j]) =====
    xorq %rcx, %rcx             # i = 0
    movq 40(%rbp), %rax         # rax = x
    movsd (%rsp), %xmm5         # xmm5 = alpha
loop4_i:
    cmpq %r12, %rcx
    jge loop4_end
    
    movsd (%rbx, %rcx, 8), %xmm0    # xmm0 = w[i]
    xorpd %xmm1, %xmm1              # xmm1 = 0.0 (accumulator)
    
    xorq %rdx, %rdx             # j = 0
loop4_j:
    cmpq %r12, %rdx
    jge loop4_j_end
    
    # Calculate A[i*n + j] index
    movq %rcx, %r11
    imulq %r12, %r11
    addq %rdx, %r11
    
    movsd (%r13, %r11, 8), %xmm2    # xmm2 = A[i*n + j]
    movsd (%rax, %rdx, 8), %xmm3    # xmm3 = x[j]
    mulsd %xmm3, %xmm2              # xmm2 = A[i*n + j] * x[j]
    addsd %xmm2, %xmm1              # xmm1 += product
    
    incq %rdx
    jmp loop4_j
loop4_j_end:
    
    mulsd %xmm5, %xmm1              # xmm1 = alpha * sum
    addsd %xmm1, %xmm0              # xmm0 = w[i] + alpha*sum
    movsd %xmm0, (%rbx, %rcx, 8)
    
    incq %rcx
    jmp loop4_i
loop4_end:
    
    # Restore callee-saved registers and return
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
