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
    
    # Stack layout after pushes (24 bytes for 6 pushes)
    # Arguments:
    # rdi = n, rsi = alpha, rdx = beta, rcx = A
    # r8 = u1, r9 = v1, 16(%rsp) = u2, 24(%rsp) = v2
    # 32(%rsp) = w, 40(%rsp) = x, 48(%rsp) = y, 56(%rsp) = z
    
    movq %rdi, %r14        # n
    movq %rcx, %r13        # A
    movq %r8, %r12         # u1
    movq %r9, %rbx         # v1
    movq 16(%rsp), %r10    # u2
    movq 24(%rsp), %r11    # v2
    movq 32(%rsp), %r15    # w
    movq 40(%rsp), %rbp    # x
    movq 48(%rsp), %r9     # y
    movq 56(%rsp), %rdx    # z
    
    # Save alpha and beta on stack
    subq $32, %rsp
    movsd %xmm0, 0(%rsp)   # alpha
    movsd %xmm1, 8(%rsp)   # beta
    
    # ======= PHASE 1: Update A matrix =======
    # A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorl %eax, %eax        # i = 0
.L1_i_loop:
    cmpq %r14, %rax
    jge .L1_done
    
    # Load u1[i], u2[i]
    movsd (%r12,%rax,8), %xmm4
    movsd (%r10,%rax,8), %xmm5
    
    # Compute row offset: i*n*8
    movq %rax, %rcx
    imulq %r14, %rcx
    shlq $3, %rcx          # multiply by 8
    
    # Inner j loop
    xorl %r8d, %r8d        # j = 0
.L1_j_loop:
    cmpq %r14, %r8
    jge .L1_next_i
    
    # Load A[i*n+j]
    movsd (%r13,%rcx,%r8,8), %xmm1
    
    # Compute u1[i]*v1[j]
    movsd (%rbx,%r8,8), %xmm2
    mulsd %xmm4, %xmm2
    
    # Compute u2[i]*v2[j]
    movsd (%r11,%r8,8), %xmm3
    mulsd %xmm5, %xmm3
    
    # Add both products
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    
    # Store back to A
    movsd %xmm1, (%r13,%rcx,%r8,8)
    
    incq %r8
    jmp .L1_j_loop
.L1_next_i:
    incq %rax
    jmp .L1_i_loop
.L1_done:

    # ======= PHASE 2: Update x with beta*A^T * y =======
    # x[i] += beta * sum_j(A[j*n+i] * y[j])
    xorl %eax, %eax        # i = 0
.L2_i_loop:
    cmpq %r14, %rax
    jge .L2_done
    
    # Load beta
    movsd 8(%rsp), %xmm4
    
    # Start with current x[i]
    movsd (%rbp,%rax,8), %xmm0
    
    # Inner loop over j
    xorl %r8d, %r8d        # j = 0
.L2_j_loop:
    cmpq %r14, %r8
    jge .L2_store
    
    # Compute address of A[j*n+i]
    movq %r8, %rcx
    imulq %r14, %rcx
    addq %rax, %rcx
    shlq $3, %rcx
    
    # Load A[j*n+i] and y[j]
    movsd (%r13,%rcx), %xmm1   # A[j*n+i]
    movsd (%r9,%r8,8), %xmm2   # y[j]
    
    # Multiply and accumulate
    mulsd %xmm1, %xmm2         # A*y
    addsd %xmm2, %xmm0         # accumulate
    
    incq %r8
    jmp .L2_j_loop
.L2_store:
    # Multiply sum by beta
    mulsd %xmm4, %xmm0
    
    # Add to existing x[i]
    addsd (%rbp,%rax,8), %xmm0
    movsd %xmm0, (%rbp,%rax,8)
    
    incq %rax
    jmp .L2_i_loop
.L2_done:
    
    # ======= PHASE 3: x[i] += z[i] =======
    xorl %eax, %eax        # i = 0
.L3_loop:
    cmpq %r14, %rax
    jge .L3_done
    
    # x[i] += z[i]
    movsd (%rdx,%rax,8), %xmm0
    addsd (%rbp,%rax,8), %xmm0
    movsd %xmm0, (%rbp,%rax,8)
    
    incq %rax
    jmp .L3_loop
.L3_done:
    
    # ======= PHASE 4: w[i] += alpha*A[i,:] * x =======
    xorl %eax, %eax        # i = 0
.L4_i_loop:
    cmpq %r14, %rax
    jge .L4_done
    
    # Load alpha
    movsd 0(%rsp), %xmm4
    
    # Compute row offset i*n*8
    movq %rax, %rcx
    imulq %r14, %rcx
    shlq $3, %rcx
    
    # Compute dot product of A[i,:] * x
    xorl %r8d, %r8d        # j = 0
    xorpd %xmm5, %xmm5     # sum = 0
.L4_j_loop:
    cmpq %r14, %r8
    jge .L4_done_inner
    
    # Load A[i*n+j]
    movsd (%r13,%rcx,%r8,8), %xmm1
    
    # Load x[j]
    movsd (%rbp,%r8,8), %xmm2
    
    # Multiply and accumulate
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm5
    
    incq %r8
    jmp .L4_j_loop
.L4_done_inner:
    # Multiply by alpha
    mulsd %xmm4, %xmm5
    
    # Add to w[i]
    movsd (%r15,%rax,8), %xmm0
    addsd %xmm5, %xmm0
    movsd %xmm0, (%r15,%rax,8)
    
    incq %rax
    jmp .L4_i_loop
.L4_done:
    
    # Restore registers and return
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    
.size gemver, .-gemver
