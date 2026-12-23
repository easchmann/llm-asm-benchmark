    .text
    .globl gemver
    .type gemver, @function

gemver:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp
    
    # Function arguments:
    # rdi = n, rsi = alpha, rdx = beta, rcx = A
    # r8 = u1, r9 = v1, 16(%rbp) = u2, 24(%rbp) = v2
    # 32(%rbp) = w, 40(%rbp) = x, 48(%rbp) = y, 56(%rbp) = z
    
    # Get stack arguments (after pushq %r15, %rsp is 8 bytes less than entry)
    movq %rdi, %r14        # n
    movq %rcx, %r13        # A
    movq %r8, %r12         # u1
    movq %r9, %rbx         # v1
    movq 8(%rsp), %r10     # u2
    movq 16(%rsp), %r11    # v2
    movq 24(%rsp), %r15    # w
    movq 32(%rsp), %rax    # x
    movq 40(%rsp), %rcx    # y
    movq 48(%rsp), %rdx    # z
    
    # We'll keep x and y in registers for later use
    movq %rax, %rbp        # x
    movq %rcx, %r9         # y
    
    # Load alpha and beta as doubles
    movsd %xmm0, -8(%rsp)  # alpha (lower 8 bytes)
    movsd %xmm1, -16(%rsp) # beta (lower 8 bytes)
    
    # ======= PHASE 1: Update A matrix =======
    # A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    movq %r14, %rax        # i loop counter = 0
.L1_i_loop:
    cmpq %rax, %r14
    je .L1_done
    
    # Load u1[i], u2[i]
    movq %r12, %rdx        # u1
    movq (%rdx,%rax,8), %xmm4
    movq %r10, %rdx        # u2
    movq (%rdx,%rax,8), %xmm5
    
    # Compute row offset: i*n
    movq %rax, %rcx
    imulq %r14, %rcx
    shlq $3, %rcx          # multiply by 8 for double size
    
    # Inner j loop
    xorl %r8d, %r8d        # j = 0
.L1_j_loop:
    cmpq %r8, %r14
    je .L1_next_i
    
    # Load A[i*n+j]
    movq %r13, %rdx
    addq %rcx, %rdx
    movsd (%rdx,%r8,8), %xmm1
    
    # Compute u1[i]*v1[j]
    movq %rbx, %rdx        # v1
    movsd (%rdx,%r8,8), %xmm2
    mulsd %xmm4, %xmm2
    
    # Compute u2[i]*v2[j]
    movq %r11, %rdx        # v2
    movsd (%rdx,%r8,8), %xmm3
    mulsd %xmm5, %xmm3
    
    # Add both products
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    
    # Store back to A
    movq %r13, %rdx
    addq %rcx, %rdx
    movsd %xmm1, (%rdx,%r8,8)
    
    incq %r8
    jmp .L1_j_loop
.L1_next_i:
    incq %rax
    jmp .L1_i_loop
.L1_done:

    # ======= PHASE 2: Update x with beta*A^T * y =======
    # x[i] += beta * sum_j(A[j*n+i] * y[j])
    movq %r14, %rax        # i loop counter
.L2_i_loop:
    cmpq %rax, %r14
    je .L2_done
    
    # Load beta
    movsd -16(%rsp), %xmm4
    
    # Compute initial x[i]
    movq %rbp, %rdx
    movsd (%rdx,%rax,8), %xmm0
    
    # Inner loop over j
    xorl %r8d, %r8d        # j = 0
.L2_j_loop:
    cmpq %r8, %r14
    je .L2_store
    
    # Compute address of A[j*n+i]
    movq %r8, %rcx
    imulq %r14, %rcx
    addq %rax, %rcx
    shlq $3, %rcx
    
    # Load A[j*n+i] and y[j]
    movq %r13, %rdx
    movsd (%rdx,%rcx), %xmm1   # A[j*n+i]
    movq %r9, %rdx
    movsd (%rdx,%r8,8), %xmm2  # y[j]
    
    # Multiply and accumulate
    mulsd %xmm1, %xmm2         # A*y
    addsd %xmm2, %xmm0         # accumulate
    
    incq %r8
    jmp .L2_j_loop
.L2_store:
    # Multiply sum by beta
    mulsd %xmm4, %xmm0
    
    # Add to existing x[i]
    movq %rbp, %rdx
    addsd (%rdx,%rax,8), %xmm0
    movsd %xmm0, (%rdx,%rax,8)
    
    incq %rax
    jmp .L2_i_loop
.L2_done:
    
    # ======= PHASE 3: x[i] += z[i] =======
    movq %r14, %rax        # i loop counter
.L3_loop:
    cmpq %rax, %r14
    je .L3_done
    
    # x[i] += z[i]
    movq %rbp, %rcx
    movsd (%rcx,%rax,8), %xmm0
    movq %rdx, %rcx        # z
    addsd (%rcx,%rax,8), %xmm0
    movq %rbp, %rcx
    movsd %xmm0, (%rcx,%rax,8)
    
    incq %rax
    jmp .L3_loop
.L3_done:
    
    # ======= PHASE 4: w[i] += alpha*A[i,:] * x =======
    movq %r14, %rax        # i loop counter
.L4_i_loop:
    cmpq %rax, %r14
    je .L4_done
    
    # Load alpha
    movsd -8(%rsp), %xmm4
    
    # Compute row offset i*n
    movq %rax, %rcx
    imulq %r14, %rcx
    shlq $3, %rcx          # multiply by 8
    
    # Compute dot product of A[i,:] * x
    xorl %r8d, %r8d        # j = 0
    xorpd %xmm5, %xmm5     # sum = 0
.L4_j_loop:
    cmpq %r8, %r14
    je .L4_done_inner
    
    # Load A[i*n+j]
    movq %r13, %rdx
    movsd (%rdx,%rcx,%r8,8), %xmm1
    
    # Load x[j]
    movq %rbp, %rdx
    movsd (%rdx,%r8,8), %xmm2
    
    # Multiply and accumulate
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm5
    
    incq %r8
    jmp .L4_j_loop
.L4_done_inner:
    # Multiply by alpha
    mulsd %xmm4, %xmm5
    
    # Add to w[i]
    movq %r15, %rdx
    movsd (%rdx,%rax,8), %xmm0
    addsd %xmm5, %xmm0
    movsd %xmm0, (%rdx,%rax,8)
    
    incq %rax
    jmp .L4_i_loop
.L4_done:
    
    # Restore registers and return
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    
.size gemver, .-gemver
