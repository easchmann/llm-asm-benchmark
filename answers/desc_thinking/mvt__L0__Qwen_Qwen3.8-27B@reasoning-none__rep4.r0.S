    .text
    .globl mvt
    .type mvt, @function
mvt:
    # System V ABI:
    # %rdi = n
    # %rsi = x1
    # %rdx = x2
    # %rcx = y_1
    # %r8  = y_2
    # %r9  = A

    # Save callee-saved registers we'll use
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    movq %rbp, %rsp
    andq $-16, %rsp  # Align stack to 16 bytes

    # Save arguments in registers
    movq %rdi, %r14   # n
    movq %rsi, %r15   # x1
    movq %rdx, %rbx   # x2
    movq %rcx, %r12   # y_1
    movq %r8,  %r13   # y_2
    # %r9 = A (keep in r9)

    # First loop:
    # for (i = 0; i < n; i++)
    #   for (j = 0; j < n; j++)
    #     x1[i] += A[i*n + j] * y_1[j]

    # Initialize outer loop
    xorq %r11, %r11   # i = 0

    .Lfirst_outer:
    cmpq %r14, %r11   # i < n?
    jge .Lfirst_done

    # Inner loop for j
    xorq %r10, %r10   # j = 0

    # Compute base of A row i: A + i*n
    movq %r11, %rax
    imulq %r14, %rax
    addq %r9, %rax    # %rax = &A[i*n]

    # Load x1[i] into xmm0
    movsd (%r15, %r11, 8), %xmm0

    .Lfirst_inner:
    cmpq %r14, %r10   # j < n?
    jge .Lfirst_inner_done

    # Load A[i*n + j]
    movsd (%rax, %r10, 8), %xmm1
    # Load y_1[j]
    movsd (%r12, %r10, 8), %xmm2
    # Multiply
    mulsd %xmm2, %xmm1
    # Add to x1[i]
    addsd %xmm1, %xmm0

    incq %r10
    jmp .Lfirst_inner

    .Lfirst_inner_done:
    # Store x1[i]
    movsd %xmm0, (%r15, %r11, 8)

    incq %r11
    jmp .Lfirst_outer

    .Lfirst_done:

    # Second loop:
    # for (i = 0; i < n; i++)
    #   for (j = 0; j < n; j++)
    #     x2[i] += A[j*n + i] * y_2[j]

    # Initialize outer loop
    xorq %r11, %r11   # i = 0

    .Lsecond_outer:
    cmpq %r14, %r11   # i < n?
    jge .Lsecond_done

    # Inner loop for j
    xorq %r10, %r10   # j = 0

    # Load x2[i] into xmm0
    movsd (%rbx, %r11, 8), %xmm0

    .Lsecond_inner:
    cmpq %r14, %r10   # j < n?
    jge .Lsecond_inner_done

    # Load A[j*n + i]:
    # offset = j*n + i
    # We can compute: A + j*n + i
    # Use: addr = A + j*n + i
    # Since we don't have a precomputed value, compute each iteration.
    # Optimization: note that A[j*n + i] = A + j*n + i
    # We can do: mov A into memory, then add i to offset
    # Let's compute: base = A + i (since i is fixed for this inner loop)
    # Then A[j*n + i] = (A + i) + j*n
    # But A is a double*, so A + i means pointer arithmetic: A + i*8 bytes
    # Actually A is already a pointer to double, so A[i] = *(A + i)
    # A[j*n + i] = *(A + j*n + i)

    # Precompute: A + i (as byte offset: A + i*8)
    # We'll use: %rax = A + i (in bytes)
    # Actually let's just compute each time.
    # 
    # A[j*n + i]:
    #   compute j*n
    #   add i
    #   multiply by 8 for byte offset
    #   add to A

    # Let's use: 
    #   %rax = r10 (j)
    #   imulq %r14, %rax  # rax = j*n
    #   addq %r11, %rax   # rax = j*n + i
    #   imulq $8, %rax    # byte offset
    #   addq %r9, %rax    # address

    movq %r10, %rax
    imulq %r14, %rax
    addq %r11, %rax
    imulq $8, %rax
    addq %r9, %rax

    # Load A[j*n + i]
    movsd (%rax), %xmm1
    # Load y_2[j]
    movsd (%r13, %r10, 8), %xmm2
    # Multiply
    mulsd %xmm2, %xmm1
    # Add to x2[i]
    addsd %xmm1, %xmm0

    incq %r10
    jmp .Lsecond_inner

    .Lsecond_inner_done:
    # Store x2[i]
    movsd %xmm0, (%rbx, %r11, 8)

    incq %r11
    jmp .Lsecond_outer

    .Lsecond_done:

    # Restore stack
    leaveq
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size mvt, .-mvt
