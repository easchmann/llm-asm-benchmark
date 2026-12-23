    .file   "gesummv.S"
    .globl  gesummv
    .type   gesummv, @function

gesummv:
    # System V x86-64 calling convention:
    # %rdi = n
    # %xmm0 = alpha (double)
    # %xmm1 = beta (double)
    # %rsi = A
    # %rdx = B
    # %rcx = tmp
    # %r8  = x
    # %r9  = y

    # Save callee-saved registers we'll use
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    pushq   %rsi
    pushq   %rdx

    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = A
    movq    %rdx, %r14      # r14 = B
    movq    %rcx, %r15      # r15 = tmp
    movq    %r8, %rbx       # rbx = x
    movq    %r9, %rsi       # rsi = y  (reusing rsi for y)

    # alpha is in %xmm0, beta is in %xmm1 (System V passes doubles in XMM registers)

    # Now we need to iterate over rows i = 0 to n-1
    # For each row i:
    #   tmp[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j]
    #   y[i]   = sum_{j=0}^{n-1} B[i*n+j] * x[j]
    #   y[i]   = alpha * tmp[i] + beta * y[i]

    # %rcx = row index i
    xorl    %ecx, %ecx

row_loop:
    # i is in %rcx
    # Compute offset for row i in A and B: i * n * 8 bytes
    movq    %r12, %rax
    imulq   %rcx, %rax
    shlq    $3, %rax          # rax = i * n * 8 (bytes)

    # Pointer to A[i][0]
    leaq    (%r13, %rax), %rdi    # rdi = &A[i][0]
    # Pointer to B[i][0]
    leaq    (%r14, %rax), %rdx    # rdx = &B[i][0]

    # Compute tmp[i] = dot(A[i], x)
    # and y[i] = dot(B[i], x)
    
    # Accumulators
    xorps   %xmm2, %xmm2     # acc_A = 0.0
    xorps   %xmm3, %xmm3     # acc_B = 0.0

    # Inner loop over j = 0 to n-1
    # %r8 = j
    xorl    %r8d, %r8d

inner_loop_A_B:
    # Load A[i][j]
    movsd   (%rdi, %r8, 8), %xmm4
    # Load x[j]
    movsd   (%rbx, %r8, 8), %xmm5
    # Multiply and add to acc_A
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm2

    # Load B[i][j]
    movsd   (%rdx, %r8, 8), %xmm6
    # x[j] is already in xmm5
    mulsd   %xmm5, %xmm6
    addsd   %xmm6, %xmm3

    incq    %r8
    cmpq    %r12, %r8
    jne     inner_loop_A_B

    # Save tmp[i]
    movsd   %xmm2, (%r15, %rcx, 8)

    # y[i] = alpha * tmp[i] + beta * y_from_B
    # xmm2 = tmp[i] (which we just computed)
    # xmm3 = dot(B[i], x) = y_before_update[i]
    # We need: y_new[i] = alpha * xmm2 + beta * xmm3
    
    # alpha * tmp[i]
    movsd   %xmm0, %xmm7       # alpha
    mulsd   %xmm2, %xmm7       # alpha * tmp[i]
    
    # beta * y_old[i]
    movsd   %xmm1, %xmm4       # beta
    mulsd   %xmm3, %xmm4       # beta * y_old[i]
    
    # sum
    addsd   %xmm4, %xmm7       # alpha*tmp + beta*y_old
    
    # Store to y[i]
    movsd   %xmm7, (%rsi, %rcx, 8)

    # Next row
    incq    %rcx
    cmpq    %r12, %rcx
    jl      row_loop

    # Restore registers
    popq    %rdx
    popq    %rsi
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size   gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
