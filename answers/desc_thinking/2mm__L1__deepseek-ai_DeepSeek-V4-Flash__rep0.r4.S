.text
.globl mm2
mm2:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A
    # Stack: after 5 pushes, original stack args at:
    #   Original: 8(%rsp) = B, 16(%rsp) = C, 24(%rsp) = D
    #   After pushes: 48(%rsp) = B, 56(%rsp) = C, 64(%rsp) = D
    
    # Store sizes in callee-saved registers
    movq %rdi, %r12          # ni
    movq %rsi, %r13          # nj
    movq %rdx, %r14          # nk
    movq %rcx, %r15          # nl
    
    # Load pointers
    movq 48(%rsp), %rbx      # B
    movq 56(%rsp), %rcx      # C
    movq 64(%rsp), %rdx      # D
    movq %r8, %rsi           # tmp
    movq %r9, %rdi           # A
    
    # Store alpha and beta in stack temporaries
    subq $16, %rsp
    movsd %xmm0, 0(%rsp)     # alpha
    movsd %xmm1, 8(%rsp)     # beta
    
    # Phase 1: tmp = alpha * A * B
    xorq %r8, %r8            # i = 0
.L1_i:
    cmpq %r12, %r8
    jge .L1_done_i
    
    xorq %r9, %r9            # j = 0
.L1_j:
    cmpq %r13, %r9
    jge .L1_done_j
    
    # acc = 0.0
    xorpd %xmm2, %xmm2
    xorq %r10, %r10          # k = 0
.L1_k:
    cmpq %r14, %r10
    jge .L1_done_k
    
    # A[i][k]
    movq %r8, %rax
    imulq %r14, %rax
    addq %r10, %rax
    movsd (%rdi, %rax, 8), %xmm3
    
    # B[k][j]
    movq %r10, %rax
    imulq %r13, %rax
    addq %r9, %rax
    movsd (%rbx, %rax, 8), %xmm4
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    incq %r10
    jmp .L1_k
.L1_done_k:
    
    # tmp[i][j] = alpha * acc
    mulsd 0(%rsp), %xmm2
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    movsd %xmm2, (%rsi, %rax, 8)
    
    incq %r9
    jmp .L1_j
.L1_done_j:
    incq %r8
    jmp .L1_i
.L1_done_i:
    
    # Phase 2: D = beta*D + tmp*C
    xorq %r8, %r8            # i = 0
.L2_i:
    cmpq %r12, %r8
    jge .L2_done_i
    
    xorq %r9, %r9            # j (column in D) = 0
.L2_j:
    cmpq %r15, %r9
    jge .L2_done_j
    
    # acc = beta * D[i][j]
    movq %r8, %rax
    imulq %r15, %rax
    addq %r9, %rax
    movsd (%rdx, %rax, 8), %xmm2
    mulsd 8(%rsp), %xmm2
    
    # sum_k tmp[i][k] * C[k][j]
    xorq %r10, %r10          # k = 0
.L2_k:
    cmpq %r13, %r10
    jge .L2_done_k
    
    # tmp[i][k]
    movq %r8, %rax
    imulq %r13, %rax
    addq %r10, %rax
    movsd (%rsi, %rax, 8), %xmm3
    
    # C[k][j]
    movq %r10, %rax
    imulq %r15, %rax
    addq %r9, %rax
    movsd (%rcx, %rax, 8), %xmm4
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    incq %r10
    jmp .L2_k
.L2_done_k:
    
    # D[i][j] = acc
    movq %r8, %rax
    imulq %r15, %rax
    addq %r9, %rax
    movsd %xmm2, (%rdx, %rax, 8)
    
    incq %r9
    jmp .L2_j
.L2_done_j:
    incq %r8
    jmp .L2_i
.L2_done_i:
    
    # Cleanup
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
