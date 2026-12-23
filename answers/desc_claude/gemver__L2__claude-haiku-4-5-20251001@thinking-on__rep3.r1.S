.globl gemver
.section .text

gemver:
    pushq %rbp
    movq %rsp, %rbp
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save floating point parameters
    movsd %xmm0, %xmm14    # alpha
    movsd %xmm1, %xmm15    # beta
    
    # Save pointer parameters to registers
    movq %r9, %r10         # u2
    movq 16(%rbp), %r11    # v2
    movq 24(%rbp), %r12    # w
    movq 32(%rbp), %r13    # x
    movq 40(%rbp), %r14    # y
    movq 48(%rbp), %r9     # z
    
    movq %rdi, %rbx        # n
    
    # ===== STEP 1: A = A + u1*v1^T + u2*v2^T =====
    xorq %r15, %r15       # i = 0
.L1_i:
    cmpq %rbx, %r15
    jge .L1_end
    
    movsd (%rcx,%r15,8), %xmm0   # u1[i]
    movsd (%r10,%r15,8), %xmm1   # u2[i]
    
    xorq %rdi, %rdi        # j = 0
.L1_j:
    cmpq %rbx, %rdi
    jge .L1_i_next
    
    movsd (%r8,%rdi,8), %xmm2    # v1[j]
    movsd (%r11,%rdi,8), %xmm3   # v2[j]
    
    movsd %xmm0, %xmm4
    mulsd %xmm2, %xmm4           # u1[i]*v1[j]
    movsd %xmm1, %xmm5
    mulsd %xmm3, %xmm5           # u2[i]*v2[j]
    addsd %xmm5, %xmm4
    
    movq %r15, %rax
    imulq %rbx, %rax
    addq %rdi, %rax
    
    addsd (%rdx,%rax,8), %xmm4
    movsd %xmm4, (%rdx,%rax,8)
    
    incq %rdi
    jmp .L1_j
.L1_i_next:
    incq %r15
    jmp .L1_i
.L1_end:
    
    # ===== STEP 2: x = x + beta*A^T*y + z =====
    xorq %r15, %r15       # i = 0
.L2_i:
    cmpq %rbx, %r15
    jge .L2_end
    
    xorpd %xmm0, %xmm0    # sum = 0
    xorq %rdi, %rdi        # j = 0
.L2_j:
    cmpq %rbx, %rdi
    jge .L2_j_end
    
    # A[j*n + i] is A^T[i,j]
    movq %rdi, %rax
    imulq %rbx, %rax
    addq %r15, %rax
    
    movsd (%rdx,%rax,8), %xmm1
    movsd (%r14,%rdi,8), %xmm2   # y[j]
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %rdi
    jmp .L2_j
.L2_j_end:
    mulsd %xmm15, %xmm0          # beta * sum
    
    movsd (%r9,%r15,8), %xmm1    # z[i]
    addsd %xmm1, %xmm0
    
    movsd (%r13,%r15,8), %xmm2   # x[i]
    addsd %xmm0, %xmm2
    movsd %xmm2, (%r13,%r15,8)
    
    incq %r15
    jmp .L2_i
.L2_end:
    
    # ===== STEP 3: w = w + alpha*A*x =====
    xorq %r15, %r15       # i = 0
.L3_i:
    cmpq %rbx, %r15
    jge .L3_end
    
    xorpd %xmm0, %xmm0    # sum = 0
    xorq %rdi, %rdi        # j = 0
.L3_j:
    cmpq %rbx, %rdi
    jge .L3_j_end
    
    movq %r15, %rax
    imulq %rbx, %rax
    addq %rdi, %rax
    
    movsd (%rdx,%rax,8), %xmm1   # A[i*n + j]
    movsd (%r13,%rdi,8), %xmm2   # x[j]
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %rdi
    jmp .L3_j
.L3_j_end:
    mulsd %xmm14, %xmm0         # alpha * sum
    
    movsd (%r12,%r15,8), %xmm1  # w[i]
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r12,%r15,8)
    
    incq %r15
    jmp .L3_i
.L3_end:
    
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    
    movq %rbp, %rsp
    popq %rbp
    ret
