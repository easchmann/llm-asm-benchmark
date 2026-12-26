/* axpy: y = a*x + y */
.globl axpy
.type axpy, @function

axpy:
    # System V: rdi = n, xmm0 = a, rsi = x, rdx = y
    # Must preserve rbx, rbp, r12-r15

    # Save callee-saved registers
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    
    # Move arguments to callee-saved regs
    movq   %rdi, %rbp        # n
    movq   %rsi, %rbx        # x
    movq   %rdx, %r12        # y
    
    # Broadcast a into all iterations using memory operations
    # Keep a on stack for tail processing
    subq   $8, %rsp
    movsd  %xmm0, (%rsp)     # save a
    
    # Process as many 4-element chunks as possible using SSE2
    movq   %rbp, %r13        # remaining = n
    xorl   %r14d, %r14d      # index = 0
    
    # Load scalar a into xmm0 for broadcast
    movsd  (%rsp), %xmm0
    
    # Broadcast a to all 4 positions in xmm0
    shufpd $0, %xmm0, %xmm0  # duplicate low 64-bit to high
    movddup %xmm0, %xmm6     # xmm6 = a,a,a,a (duplicated twice)
    
    shrq   $2, %r15          # r15 = n/4 (this will be our chunk counter)
    movq   %r13, %r15        # r15 = n
    shrq   $2, %r15          # r15 = n/4
    
    testq  %r15, %r15
    jz     .Ltail
    
.Lloop4:
    # Process 4 elements
    movupd (%rbx,%r14,8), %xmm1   # x[i..i+1] (low 128)
    movupd 8(%rbx,%r14,8), %xmm2  # x[i+2..i+3] (next 128)
    movupd (%r12,%r14,8), %xmm3   # y[i..i+1] (low 128)
    movupd 8(%r12,%r14,8), %xmm4  # y[i+2..i+3] (next 128)
    
    # a*x
    mulpd  %xmm6, %xmm1
    mulpd  %xmm6, %xmm2
    # + y
    addpd  %xmm3, %xmm1
    addpd  %xmm4, %xmm2
    
    # Store back
    movupd %xmm1, (%r12,%r14,8)
    movupd %xmm2, 8(%r12,%r14,8)
    
    addq   $4, %r14
    decq   %r15
    jnz    .Lloop4
    
.Ltail:
    # Process remaining elements (n % 4)
    movq   %rbp, %r15
    andq   $3, %r15          # r15 = n % 4
    
    # Load scalar a back into xmm0
    movsd  (%rsp), %xmm0
    
    testq  %r15, %r15
    jz     .Ldone
    
.Ltail_loop:
    # Process one element
    movsd  (%rbx,%r14,8), %xmm1   # x[i]
    movsd  (%r12,%r14,8), %xmm2   # y[i]
    mulsd  %xmm0, %xmm1           # a*x[i]
    addsd  %xmm2, %xmm1           # a*x[i] + y[i]
    movsd  %xmm1, (%r12,%r14,8)
    
    incq   %r14
    decq   %r15
    jnz    .Ltail_loop
    
.Ldone:
    # Restore stack
    addq   $8, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

.size axpy, .-axpy
