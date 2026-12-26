/* axpy: y = a*x + y */
.globl axpy
.type axpy, @function

axpy:
    # System V: rdi = n, xmm0 = a, rsi = x, rdx = y
    # Save callee-saved registers
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    
    # Move arguments to callee-saved regs
    movq   %rdi, %rbp        # n
    movq   %rsi, %rbx        # x
    movq   %rdx, %r12        # y
    
    # Broadcast a into xmm6 (4 doubles for AVX/SSE)
    # Use movddup to duplicate low 64-bit to high 64-bit
    movddup %xmm0, %xmm6     # xmm6 = a,a
    
    # Process 4-element chunks using SSE2
    xorl   %r13d, %r13d      # index = 0
    movq   %rbp, %r14        # remaining = n
    
    # Process 4 at a time
    movq   %r14, %r15
    shrq   $2, %r15          # r15 = n/4
    
    testq  %r15, %r15
    jz     .Ltail
    
.Lloop4:
    # Process 4 elements: x[i..i+3], y[i..i+3]
    movupd (%rbx,%r13,8), %xmm1   # x[i..i+1]
    movupd 8(%rbx,%r13,8), %xmm2  # x[i+2..i+3]
    movupd (%r12,%r13,8), %xmm3   # y[i..i+1]
    movupd 8(%r12,%r13,8), %xmm4  # y[i+2..i+3]
    
    # a*x
    mulpd  %xmm6, %xmm1
    mulpd  %xmm6, %xmm2
    # + y
    addpd  %xmm3, %xmm1
    addpd  %xmm4, %xmm2
    
    # Store back
    movupd %xmm1, (%r12,%r13,8)
    movupd %xmm2, 8(%r12,%r13,8)
    
    addq   $4, %r13
    decq   %r15
    jnz    .Lloop4
    
.Ltail:
    # Process remaining elements (n % 4)
    movq   %rbp, %r15
    andq   $3, %r15          # r15 = n % 4
    
    testq  %r15, %r15
    jz     .Ldone
    
    # Load scalar a for scalar tail processing
    movddup %xmm0, %xmm5     # xmm5 = a,a for scalar use
    
.Ltail_loop:
    # Process one element using scalar ops
    movsd  (%rbx,%r13,8), %xmm1   # x[i]
    movsd  (%r12,%r13,8), %xmm2   # y[i]
    mulsd  %xmm5, %xmm1           # a*x[i]
    addsd  %xmm2, %xmm1           # a*x[i] + y[i]
    movsd  %xmm1, (%r12,%r13,8)
    
    incq   %r13
    decq   %r15
    jnz    .Ltail_loop
    
.Ldone:
    # Restore registers
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

.size axpy, .-axpy
