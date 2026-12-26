    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # System V calling convention:
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

    movq %rdi, %r15        # n
    movq %rsi, %r12        # A
    movq %rdx, %r13        # B
    movq %rcx, %r14        # tmp
    movq %r8, %rbx         # x
    movq %r9, %rcx         # y

    # Store alpha and beta on the stack for later use
    subq $16, %rsp
    movsd %xmm0, (%rsp)    # alpha
    movsd %xmm1, 8(%rsp)   # beta

    xorl %r10d, %r10d      # i = 0

.L_outer_loop:
    cmpq %r15, %r10
    jge .L_done

    # Compute i*n
    movq %r10, %rax
    imulq %r15, %rax       # rax = i*n

    # A_row = A + i*n
    movq %r12, %r11
    addq %rax, %r11        # r11 = A_row

    # B_row = B + i*n
    movq %r13, %r8
    addq %rax, %r8         # r8 = B_row

    # Compute dot product A*x -> sum in xmm0
    xorpd %xmm0, %xmm0
    xorl %r9d, %r9d        # j = 0

.L_A_dot:
    cmpq %r15, %r9
    jge .L_A_dot_done
    movsd (%r11,%r9,8), %xmm2   # A[i*n+j]
    movsd (%rbx,%r9,8), %xmm3   # x[j]
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0
    incq %r9
    jmp .L_A_dot

.L_A_dot_done:
    # Store tmp[i] = A*x result
    movsd %xmm0, (%r14,%rax,8)

    # Compute dot product B*x -> sum in xmm0
    xorpd %xmm0, %xmm0
    xorl %r9d, %r9d        # j = 0

.L_B_dot:
    cmpq %r15, %r9
    jge .L_B_dot_done
    movsd (%r8,%r9,8), %xmm2    # B[i*n+j]
    movsd (%rbx,%r9,8), %xmm3   # x[j]
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0
    incq %r9
    jmp .L_B_dot

.L_B_dot_done:
    # Now xmm0 = B*x result
    # Load tmp[i] into xmm1
    movsd (%r14,%rax,8), %xmm1

    # Compute alpha * tmp[i]
    mulsd (%rsp), %xmm1

    # Compute beta * (B*x)
    mulsd 8(%rsp), %xmm0

    # Add them: result = alpha*tmp[i] + beta*(B*x)
    addsd %xmm0, %xmm1

    # Store to y[i]
    movsd %xmm1, (%rcx,%rax,8)

    incq %r10
    jmp .L_outer_loop

.L_done:
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size gesummv, .-gesummv
