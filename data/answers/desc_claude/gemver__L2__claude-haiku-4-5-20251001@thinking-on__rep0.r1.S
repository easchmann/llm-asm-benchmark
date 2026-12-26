.globl gemver

gemver:
    # Parameters (System V calling convention):
    # rdi = n
    # xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
    # [rsp+8] = w, [rsp+16] = x, [rsp+24] = y, [rsp+32] = z
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Load stack arguments into registers
    movq 16(%rbp), %r10    # w
    movq 24(%rbp), %r11    # x
    movq 32(%rbp), %r12    # y
    movq 40(%rbp), %r13    # z
    
    # Save alpha and beta on local stack
    subq $16, %rsp
    movsd %xmm0, (%rsp)    # alpha at [rsp]
    movsd %xmm1, 8(%rsp)   # beta at [rsp+8]
    
    # Step 1: A = A + u1*v1^T + u2*v2^T
    xorq %r14, %r14        # i = 0
.L1_loop_i:
    cmpq %rdi, %r14
    jge .L1_end
    
    movq %r14, %rax
    imulq %rdi, %rax       # rax = i*n
    
    movsd (%rdx, %r14, 8), %xmm2  # u1[i]
    movsd (%r8, %r14, 8), %xmm3   # u2[i]
    
    xorq %r15, %r15        # j = 0
.L1_loop_j:
    cmpq %rdi, %r15
    jge .L1_loop_j_end
    
    movsd (%rcx, %r15, 8), %xmm4  # v1[j]
    movsd (%r9, %r15, 8), %xmm5   # v2[j]
    
    movq %rax, %rbx
    addq %r15, %rbx        # rbx = i*n+j
    
    movsd (%rsi, %rbx, 8), %xmm6  # A[i*n+j]
    
    movsd %xmm2, %xmm7
    mulsd %xmm4, %xmm7    # u1[i]*v1[j]
    addsd %xmm7, %xmm6
    
    movsd %xmm3, %xmm7
    mulsd %xmm5, %xmm7    # u2[i]*v2[j]
    addsd %xmm7, %xmm6
    
    movsd %xmm6, (%rsi, %rbx, 8)
    
    incq %r15
    jmp .L1_loop_j
    
.L1_loop_j_end:
    incq %r14
    jmp .L1_loop_i
.L1_end:
    
    # Step 2: x = x + beta*A^T*y + z
    movsd 8(%rsp), %xmm0  # beta
    
    xorq %r14, %r14        # i = 0
.L2_loop_i:
    cmpq %rdi, %r14
    jge .L2_end
    
    xorpd %xmm4, %xmm4    # temp = 0.0
    
    xorq %r15, %r15        # j = 0
.L2_loop_j:
    cmpq %rdi, %r15
    jge .L2_loop_j_end
    
    movq %r15, %rax
    imulq %rdi, %rax       # rax = j*n
    addq %r14, %rax        # rax = j*n+i
    
    movsd (%rsi, %rax, 8), %xmm5  # A[j*n+i]
    movsd (%r12, %r15, 8), %xmm6  # y[j]
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    
    incq %r15
    jmp .L2_loop_j
    
.L2_loop_j_end:
    mulsd %xmm0, %xmm4    # beta*temp
    addsd (%r13, %r14, 8), %xmm4  # +z[i]
    addsd (%r11, %r14, 8), %xmm4  # +x[i]
    movsd %xmm4, (%r11, %r14, 8)
    
    incq %r14
    jmp .L2_loop_i
.L2_end:
    
    # Step 3: w = w + alpha*A*x
    movsd (%rsp), %xmm0   # alpha
    
    xorq %r14, %r14        # i = 0
.L3_loop_i:
    cmpq %rdi, %r14
    jge .L3_end
    
    movq %r14, %rax
    imulq %rdi, %rax       # rax = i*n
    
    xorpd %xmm4, %xmm4    # temp = 0.0
    
    xorq %r15, %r15        # j = 0
.L3_loop_j:
    cmpq %rdi, %r15
    jge .L3_loop_j_end
    
    movq %rax, %rbx
    addq %r15, %rbx        # rbx = i*n+j
    
    movsd (%rsi, %rbx, 8), %xmm5  # A[i*n+j]
    movsd (%r11, %r15, 8), %xmm6  # x[j]
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    
    incq %r15
    jmp .L3_loop_j
    
.L3_loop_j_end:
    mulsd %xmm0, %xmm4    # alpha*temp
    addsd (%r10, %r14, 8), %xmm4  # +w[i]
    movsd %xmm4, (%r10, %r14, 8)
    
    incq %r14
    jmp .L3_loop_i
.L3_end:
    
    # Cleanup
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
