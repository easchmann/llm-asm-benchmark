.text
.globl mm3

mm3:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Arguments:
    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %rcx = nl
    # %r8 = nm
    # %r9 = E
    # 16(%rbp) = A
    # 24(%rbp) = B
    # 32(%rbp) = F
    # 40(%rbp) = C
    # 48(%rbp) = D
    # 56(%rbp) = G
    
    # ===== COMPUTE E = A * B =====
    movq 16(%rbp), %r10
    movq 24(%rbp), %r11
    
    xorq %r12, %r12
.E_i:
    cmpq %rdi, %r12
    jge .E_end
    
    xorq %r13, %r13
.E_j:
    cmpq %rsi, %r13
    jge .E_next_i
    
    xorpd %xmm0, %xmm0
    xorq %r14, %r14
    
.E_k:
    cmpq %rdx, %r14
    jge .E_store
    
    movq %r12, %rax
    imulq %rdx, %rax
    addq %r14, %rax
    movsd (%r10, %rax, 8), %xmm1
    
    movq %r14, %rax
    imulq %rsi, %rax
    addq %r13, %rax
    movsd (%r11, %rax, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r14
    jmp .E_k
    
.E_store:
    movq %r12, %rax
    imulq %rsi, %rax
    addq %r13, %rax
    movsd %xmm0, (%r9, %rax, 8)
    
    incq %r13
    jmp .E_j
    
.E_next_i:
    incq %r12
    jmp .E_i
    
.E_end:
    # ===== COMPUTE F = C * D =====
    movq 40(%rbp), %r10
    movq 48(%rbp), %r11
    movq 32(%rbp), %r15
    
    xorq %r12, %r12
.F_i:
    cmpq %rsi, %r12
    jge .F_end
    
    xorq %r13, %r13
.F_j:
    cmpq %rcx, %r13
    jge .F_next_i
    
    xorpd %xmm0, %xmm0
    xorq %r14, %r14
    
.F_k:
    cmpq %r8, %r14
    jge .F_store
    
    movq %r12, %rax
    imulq %r8, %rax
    addq %r14, %rax
    movsd (%r10, %rax, 8), %xmm1
    
    movq %r14, %rax
    imulq %rcx, %rax
    addq %r13, %rax
    movsd (%r11, %rax, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r14
    jmp .F_k
    
.F_store:
    movq %r12, %rax
    imulq %rcx, %rax
    addq %r13, %rax
    movsd %xmm0, (%r15, %rax, 8)
    
    incq %r13
    jmp .F_j
    
.F_next_i:
    incq %r12
    jmp .F_i
    
.F_end:
    # ===== COMPUTE G = E * F =====
    movq 32(%rbp), %r10
    movq 56(%rbp), %r11
    
    xorq %r12, %r12
.G_i:
    cmpq %rdi, %r12
    jge .G_end
    
    xorq %r13, %r13
.G_j:
    cmpq %rcx, %r13
    jge .G_next_i
    
    xorpd %xmm0, %xmm0
    xorq %r14, %r14
    
.G_k:
    cmpq %rsi, %r14
    jge .G_store
    
    movq %r12, %rax
    imulq %rsi, %rax
    addq %r14, %rax
    movsd (%r9, %rax, 8), %xmm1
    
    movq %r14, %rax
    imulq %rcx, %rax
    addq %r13, %rax
    movsd (%r10, %rax, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r14
    jmp .G_k
    
.G_store:
    movq %r12, %rax
    imulq %rcx, %rax
    addq %r13, %rax
    movsd %xmm0, (%r11, %rax, 8)
    
    incq %r13
    jmp .G_j
    
.G_next_i:
    incq %r12
    jmp .G_i
    
.G_end:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq
