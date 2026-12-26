.globl mm2
mm2:
    pushq %rbp
    movq %rsp, %rbp
    
    pushq %rbx
    pushq %r12
    pushq %r13
    
    movq 16(%rbp), %r8   # tmp
    movq 24(%rbp), %r9   # A
    movq 32(%rbp), %r10  # B
    movq 40(%rbp), %r11  # C
    movq 48(%rbp), %r12  # D
    
    # Step 1: tmp = alpha * (A * B)
    xorq %r13, %r13
.L1_i:
    cmpq %r13, %rdi
    jge .L1_end
    
    xorq %r14, %r14
.L1_j:
    cmpq %r14, %rsi
    jge .L1_j_end
    
    xorpd %xmm4, %xmm4
    
    xorq %r15, %r15
.L1_k:
    cmpq %r15, %rdx
    jge .L1_k_end
    
    movq %r13, %rax
    imulq %rdx, %rax
    addq %r15, %rax
    movsd (%r9, %rax, 8), %xmm5
    
    movq %r15, %rax
    imulq %rsi, %rax
    addq %r14, %rax
    movsd (%r10, %rax, 8), %xmm6
    
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    
    incq %r15
    jmp .L1_k
    
.L1_k_end:
    mulsd %xmm0, %xmm4
    
    movq %r13, %rax
    imulq %rsi, %rax
    addq %r14, %rax
    movsd %xmm4, (%r8, %rax, 8)
    
    incq %r14
    jmp .L1_j
    
.L1_j_end:
    incq %r13
    jmp .L1_i
    
.L1_end:
    
    # Step 2: D = beta*D + tmp*C
    xorq %r13, %r13
.L2_i:
    cmpq %r13, %rdi
    jge .L2_end
    
    xorq %r14, %r14
.L2_l:
    cmpq %r14, %rcx
    jge .L2_l_end
    
    movq %r13, %rax
    imulq %rcx, %rax
    addq %r14, %rax
    movsd (%r12, %rax, 8), %xmm4
    mulsd %xmm1, %xmm4
    
    xorpd %xmm5, %xmm5
    
    xorq %r15, %r15
.L2_j:
    cmpq %r15, %rsi
    jge .L2_j_end
    
    movq %r13, %rax
    imulq %rsi, %rax
    addq %r15, %rax
    movsd (%r8, %rax, 8), %xmm6
    
    movq %r15, %rax
    imulq %rcx, %rax
    addq %r14, %rax
    movsd (%r11, %rax, 8), %xmm7
    
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    
    incq %r15
    jmp .L2_j
    
.L2_j_end:
    addsd %xmm5, %xmm4
    
    movq %r13, %rax
    imulq %rcx, %rax
    addq %r14, %rax
    movsd %xmm4, (%r12, %rax, 8)
    
    incq %r14
    jmp .L2_l
    
.L2_l_end:
    incq %r13
    jmp .L2_i
    
.L2_end:
    
    popq %r13
    popq %r12
    popq %rbx
    
    popq %rbp
    retq
