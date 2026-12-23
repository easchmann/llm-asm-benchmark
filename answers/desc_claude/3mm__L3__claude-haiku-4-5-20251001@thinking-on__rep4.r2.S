.globl mm3
mm3:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp              # Space for E pointer
    
    # Save parameters to callee-saved registers
    movq %rdi, %r12            # r12 = ni
    movq %rsi, %r13            # r13 = nj
    movq %rdx, %r14            # r14 = nk
    movq %rcx, %r15            # r15 = nl
    movq %r8, %rbx             # rbx = nm
    movq %r9, (%rsp)           # Save E pointer on stack
    
    # Step 1: Compute E = A * B
    movq 16(%rbp), %rax        # rax = A
    movq 24(%rbp), %rcx        # rcx = B
    
    xorq %rsi, %rsi            # i = 0
.loop1_i:
    cmpq %r12, %rsi
    jge .end_step1
    
    xorq %rdx, %rdx            # j = 0
.loop1_j:
    cmpq %r13, %rdx
    jge .end_step1_j
    
    movq %rsi, %r8
    imulq %r13, %r8
    addq %rdx, %r8
    
    xorpd %xmm0, %xmm0
    
    xorq %r10, %r10            # k = 0
.loop1_k:
    cmpq %r14, %r10
    jge .end_step1_k
    
    movq %rsi, %r11
    imulq %r14, %r11
    addq %r10, %r11
    movsd (%rax,%r11,8), %xmm1
    
    movq %r10, %r11
    imulq %r13, %r11
    addq %rdx, %r11
    movsd (%rcx,%r11,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r10
    jmp .loop1_k
    
.end_step1_k:
    movq (%rsp), %r9           # r9 = E
    movsd %xmm0, (%r9,%r8,8)
    
    incq %rdx
    jmp .loop1_j
    
.end_step1_j:
    incq %rsi
    jmp .loop1_i
    
.end_step1:
    # Step 2: Compute F = C * D
    movq 40(%rbp), %rax        # rax = C
    movq 48(%rbp), %rcx        # rcx = D
    movq 32(%rbp), %r8         # r8 = F
    
    xorq %rsi, %rsi            # j = 0
.loop2_j:
    cmpq %r13, %rsi
    jge .end_step2
    
    xorq %rdx, %rdx            # l = 0
.loop2_l:
    cmpq %r15, %rdx
    jge .end_step2_l
    
    movq %rsi, %r11
    imulq %r15, %r11
    addq %rdx, %r11
    
    xorpd %xmm0, %xmm0
    
    xorq %r10, %r10            # m = 0
.loop2_m:
    cmpq %rbx, %r10
    jge .end_step2_m
    
    movq %rsi, %r9
    imulq %rbx, %r9
    addq %r10, %r9
    movsd (%rax,%r9,8), %xmm1
    
    movq %r10, %r9
    imulq %r15, %r9
    addq %rdx, %r9
    movsd (%rcx,%r9,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r10
    jmp .loop2_m
    
.end_step2_m:
    movsd %xmm0, (%r8,%r11,8)
    
    incq %rdx
    jmp .loop2_l
    
.end_step2_l:
    incq %rsi
    jmp .loop2_j
    
.end_step2:
    # Step 3: Compute G = E * F
    movq 56(%rbp), %rax        # rax = G
    movq 32(%rbp), %rcx        # rcx = F
    movq (%rsp), %r9           # r9 = E
    
    xorq %rsi, %rsi            # i = 0
.loop3_i:
    cmpq %r12, %rsi
    jge .end_step3
    
    xorq %rdx, %rdx            # l = 0
.loop3_l:
    cmpq %r15, %rdx
    jge .end_step3_l
    
    movq %rsi, %r8
    imulq %r15, %r8
    addq %rdx, %r8
    
    xorpd %xmm0, %xmm0
    
    xorq %r10, %r10            # j = 0
.loop3_j:
    cmpq %r13, %r10
    jge .end_step3_j
    
    movq %rsi, %r11
    imulq %r13, %r11
    addq %r10, %r11
    movsd (%r9,%r11,8), %xmm1
    
    movq %r10, %r11
    imulq %r15, %r11
    addq %rdx, %r11
    movsd (%rcx,%r11,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r10
    jmp .loop3_j
    
.end_step3_j:
    movsd %xmm0, (%rax,%r8,8)
    
    incq %rdx
    jmp .loop3_l
    
.end_step3_l:
    incq %rsi
    jmp .loop3_i
    
.end_step3:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
