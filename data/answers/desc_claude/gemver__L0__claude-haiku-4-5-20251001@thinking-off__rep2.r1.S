.globl gemver

gemver:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $32, %rsp
    
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
    # 16(%rbp) = w, 24(%rbp) = x, 32(%rbp) = y, 40(%rbp) = z
    
    movq %rdi, %r14                 # r14 = n
    movsd %xmm0, -8(%rbp)           # store alpha
    movsd %xmm1, -16(%rbp)          # store beta
    
    movq 16(%rbp), %r10             # r10 = w
    movq 24(%rbp), %r11             # r11 = x
    movq 32(%rbp), %r12             # r12 = y
    movq 40(%rbp), %r13             # r13 = z
    
    movq %r8, -24(%rbp)             # save u2 pointer
    movq %r9, -32(%rbp)             # save v2 pointer
    
    # Phase 1: Update A matrix
    xorl %r8d, %r8d                 # i = 0
    
.phase1_i:
    cmpq %r14, %r8
    jge .phase1_end
    
    movq %r8, %rax
    imulq $8, %rax
    movsd (%rdx,%rax), %xmm2        # xmm2 = u1[i]
    
    xorl %r9d, %r9d                 # j = 0
    
.phase1_j:
    cmpq %r14, %r9
    jge .phase1_i_next
    
    movq %r8, %rax
    imulq %r14, %rax
    addq %r9, %rax
    imulq $8, %rax
    
    movq %r9, %rbx
    imulq $8, %rbx
    movsd (%rcx,%rbx), %xmm3        # xmm3 = v1[j]
    
    movsd (%rsi,%rax), %xmm4        # xmm4 = A[i*n+j]
    movsd %xmm2, %xmm5
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm4
    
    # Add u2[i] * v2[j]
    movq -24(%rbp), %rbx            # rbx = u2
    movsd (%rbx,%rax), %xmm5        # load u2[i] - wait, need to recalc
    movq %r8, %rax
    imulq $8, %rax
    movsd (%rbx,%rax), %xmm5        # xmm5 = u2[i]
    movq -32(%rbp), %rbx            # rbx = v2
    movq %r9, %rax
    imulq $8, %rax
    movsd (%rbx,%rax), %xmm3        # xmm3 = v2[j]
    mulsd %xmm5, %xmm3
    addsd %xmm3, %xmm4
    
    # Store back
    movq %r8, %rax
    imulq %r14, %rax
    addq %r9, %rax
    imulq $8, %rax
    movsd %xmm4, (%rsi,%rax)
    
    incq %r9
    jmp .phase1_j
    
.phase1_i_next:
    incq %r8
    jmp .phase1_i
    
.phase1_end:
    
    # Phase 2: Update x
    xorl %r8d, %r8d                 # i = 0
    
.phase2_i:
    cmpq %r14, %r8
    jge .phase2_end
    
    movq %r8, %rax
    imulq $8, %rax
    movsd (%r11,%rax), %xmm6        # xmm6 = x[i]
    
    xorl %r9d, %r9d                 # j = 0
    
.phase2_j:
    cmpq %r14, %r9
    jge .phase2_i_next
    
    movq %r9, %rax
    imulq %r14, %rax
    addq %r8, %rax
    imulq $8, %rax
    movsd (%rsi,%rax), %xmm2        # xmm2 = A[j*n+i]
    
    movq %r9, %rbx
    imulq $8, %rbx
    movsd (%r12,%rbx), %xmm3        # xmm3 = y[j]
    
    movsd -16(%rbp), %xmm4          # xmm4 = beta
    movsd %xmm4, %xmm5
    mulsd %xmm2, %xmm5
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm6
    
    incq %r9
    jmp .phase2_j
    
.phase2_i_next:
    movq %r8, %rax
    imulq $8, %rax
    movsd %xmm6, (%r11,%rax)
    
    incq %r8
    jmp .phase2_i
    
.phase2_end:
    
    # Phase 3: x[i] += z[i]
    xorl %r8d, %r8d
    
.phase3_loop:
    cmpq %r14, %r8
    jge .phase3_end
    
    movq %r8, %rax
    imulq $8, %rax
    movsd (%r11,%rax), %xmm2
    movsd (%r13,%rax), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r11,%rax)
    
    incq %r8
    jmp .phase3_loop
    
.phase3_end:
    
    # Phase 4: Update w
    xorl %r8d, %r8d                 # i = 0
    
.phase4_i:
    cmpq %r14, %r8
    jge .phase4_end
    
    movq %r8, %rax
    imulq $8, %rax
    movsd (%r10,%rax), %xmm6        # xmm6 = w[i]
    
    xorl %r9d, %r9d                 # j = 0
    
.phase4_j:
    cmpq %r14, %r9
    jge .phase4_i_next
    
    movq %r8, %rax
    imulq %r14, %rax
    addq %r9, %rax
    imulq $8, %rax
    movsd (%rsi,%rax), %xmm2        # xmm2 = A[i*n+j]
    
    movq %r9, %rbx
    imulq $8, %rbx
    movsd (%r11,%rbx), %xmm3        # xmm3 = x[j]
    
    movsd -8(%rbp), %xmm4           # xmm4 = alpha
    movsd %xmm4, %xmm5
    mulsd %xmm2, %xmm5
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm6
    
    incq %r9
    jmp .phase4_j
    
.phase4_i_next:
    movq %r8, %rax
    imulq $8, %rax
    movsd %xmm6, (%r10,%rax)
    
    incq %r8
    jmp .phase4_i
    
.phase4_end:
    
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
