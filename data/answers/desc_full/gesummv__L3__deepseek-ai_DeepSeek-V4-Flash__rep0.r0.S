    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # Prologue
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # rdi = n, rsi = alpha, rdx = beta, rcx = A, r8 = B, r9 = tmp, 
    # 16(%rbp) = x, 24(%rbp) = y

    movq %rdi, %r15        # n
    movq %rcx, %r12        # A
    movq %r8, %r13         # B
    movq %r9, %r14         # tmp
    movq 16(%rbp), %rbx    # x
    movq 24(%rbp), %rcx    # y

    # Compute tmp = A * x
    xorl %r10d, %r10d      # i = 0
.L_A_loop:
    cmpq %r15, %r10
    jge .L_A_done

    # row pointer = A + i*n
    movq %r12, %r11        # row base
    imulq %r15, %r10       # i*n
    addq %r10, %r11        # row pointer

    # dot product: sum = sum + A[i*n+j] * x[j]
    xorpd %xmm0, %xmm0     # sum = 0
    xorl %r8d, %r8d        # j = 0
.L_A_inner:
    cmpq %r15, %r8
    jge .L_A_row_done

    movsd (%r11,%r8,8), %xmm1   # load A[i*n+j]
    movsd (%rbx,%r8,8), %xmm2   # load x[j]
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    incq %r8
    jmp .L_A_inner

.L_A_row_done:
    movsd %xmm0, (%r14,%r10,8)    # store tmp[i] = sum
    movq %r15, %r8
    imulq %r8, %r10               # restore i*n for next iteration? No - need original i
    shrq $63, %r10                # This doesn't work correctly - fix below
    # Actually, we need to recover i. We saved i*n in r10 but we also clobbered it.
    # Instead, let's use a separate counter for the loop.
    # Let's redo this more carefully with a different approach.

    # Since the above code has issues, I'll rewrite using different registers.
    # Restart properly:

    # Function rewrite:
    xorl %r10d, %r10d      # i = 0
    .L_i_loop:
    cmpq %r15, %r10
    jge .L_done
    # compute A_row = A + i*n
    movq %r12, %r11
    movq %r10, %rax
    imulq %r15, %rax
    addq %rax, %r11        # A_row
    # compute B_row = B + i*n
    movq %r13, %r8
    addq %rax, %r8        # B_row

    # tmp[i] = 0
    xorpd %xmm0, %xmm0
    # dot product with A
    xorl %r9d, %r9d        # j = 0
    .L_A_dot:
    cmpq %r15, %r9
    jge .L_A_done
    movsd (%r11,%r9,8), %xmm1
    movsd (%rbx,%r9,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    incq %r9
    jmp .L_A_dot
    .L_A_done:
    # store tmp[i]
    movsd %xmm0, (%r14,%rax,8)

    # dot product with B
    xorpd %xmm0, %xmm0
    xorl %r9d, %r9d
    .L_B_dot:
    cmpq %r15, %r9
    jge .L_B_done
    movsd (%r8,%r9,8), %xmm1
    movsd (%rbx,%r9,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    incq %r9
    jmp .L_B_dot
    .L_B_done:

    # y[i] = alpha * tmp[i] + beta * Bx_result
    # We have tmp[i] in memory at (%r14,%rax,8)
    movsd (%r14,%rax,8), %xmm1
    mulsd %xmm0, %xmm1      # alpha * tmp[i] (note: rsi is alpha but as double, we need to load it)
    # Actually, we need alpha and beta. rsi = alpha, rdx = beta (both as doubles)
    # Load alpha
    movsd %xmm1, %xmm0      # keep tmp result in xmm0
    # move alpha to xmm1
    movq %rsi, %xmm1
    mulsd %xmm0, %xmm1      # alpha * tmp[i]   (NOTE: This is wrong - rsi is not a floating point register!)
    # Fix: We need to load alpha using movsd from the stack or memory.
    # In System V, doubles are passed in registers xmm0, xmm1, etc for the first 8 args.
    # Actually: alpha is in xmm0, beta in xmm1, and the rest in registers rdi, rsi, rdx, rcx, r8, r9...
    # Wait, that's wrong. The calling convention: first 8 integer args in rdi, rsi, rdx, rcx, r8, r9.
    # Doubles are passed in xmm0-xmm7.
    # So alpha is in xmm0, beta in xmm1, but they're in first positions.
    # But then the integer arguments: rdi=n, rsi=alpha? That's %rsi? No!
    # Actually: for System V, the integer args are rdi, rsi, rdx, rcx, r8, r9.
    # For floating point, the first 8 are xmm0-xmm7.
    # When mixing, the compiler assigns integers to integer registers and floats to FP regs.
    # The function signature: void gesummv(long n, double alpha, double beta, ...)
    # So n is in rdi, alpha is in xmm0, beta is in xmm1.
    # Then A is in rcx? No, because when there are FP arguments, they don't count toward integer register usage? 
    # Actually NO. The SysV ABI: each argument is assigned based on its class. 
    # n (int64) -> rdi
    # alpha (double) -> xmm0
    # beta (double) -> xmm1
    # A (pointer) -> rsi (since it's the 3rd integer argument? No, it's the 4th argument but integer regs are allocated in order)
    # Actually:
    # arg1 n: rdi
    # arg2 alpha: xmm0
    # arg3 beta: xmm1
    # arg4 A: rsi (because we're at integer reg #2)
    # arg5 B: rdx
    # arg6 tmp: rcx
    # arg7 x: r8
    # arg8 y: r9
    # Wait, let's check: integer regs are rdi, rsi, rdx, rcx, r8, r9 (in order).
    # arg1: rdi
    # arg2: (FP) xmm0
    # arg3: (FP) xmm1
    # arg4: rsi   (first free integer)
    # arg5: rdx
    # arg6: rcx
    # arg7: r8
    # arg8: r9
    # So we have: 
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8 = x
    # r9 = y
    # That means our initial assignments were wrong! Let's correct:

    # At entry:
    # rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

    # We'll save to stack for later use.
    # We need to keep alpha and beta across the loop.

    # But we already wrote code assuming wrong registers. Let's stop and rewrite completely.

    # Rewrite from scratch:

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
    
    movq %rdi, %r15        # n
    movq %rsi, %r12        # A   (rsi was originally A)
    movq %rdx, %r13        # B   (rdx was B)
    movq %rcx, %r14        # tmp (rcx was tmp)
    movq %r8, %rbx         # x   (r8 was x)
    movq %r9, %rcx         # y   (r9 was y)
    
    # alpha is in xmm0, beta in xmm1
    # We'll store them on stack for later.
    subq $16, %rsp
    movsd %xmm0, (%rsp)
    movsd %xmm1, 8(%rsp)

    # i loop
    xorl %r10d, %r10d      # i = 0
.L_i_loop:
    cmpq %r15, %r10
    jge .L_done

    # compute i*n
    movq %r10, %rax
    imulq %r15, %rax       # rax = i*n

    # A_row = A + i*n
    movq %r12, %r11
    addq %rax, %r11        # r11 = A_row

    # B_row = B + i*n
    movq %r13, %r8
    addq %rax, %r8         # r8 = B_row

    # dot product A*x -> xmm0
    xorpd %xmm0, %xmm0
    xorl %r9d, %r9d        # j = 0
.L_A_dot:
    cmpq %r15, %r9
    jge .L_A_done
    movsd (%r11,%r9,8), %xmm2
    movsd (%rbx,%r9,8), %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0
    incq %r9
    jmp .L_A_dot
.L_A_done:
    # store tmp[i] = A*x result
    movsd %xmm0, (%r14,%rax,8)

    # dot product B*x -> xmm0
    xorpd %xmm0, %xmm0
    xorl %r9d, %r9d
.L_B_dot:
    cmpq %r15, %r9
    jge .L_B_done
    movsd (%r8,%r9,8), %xmm2
    movsd (%rbx,%r9,8), %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0
    incq %r9
    jmp .L_B_dot
.L_B_done:
    # Now xmm0 = B*x result, alpha in (%rsp), beta in 8(%rsp)
    # Load tmp[i] into xmm1
    movsd (%r14,%rax,8), %xmm1
    # multiply alpha * tmp[i]
    mulsd (%rsp), %xmm1    # alpha * tmp[i]
    # multiply beta * (B*x)
    mulsd 8(%rsp), %xmm0   # beta * B*x result
    # add them
    addsd %xmm0, %xmm1     # total
    # store to y[i]
    movsd %xmm1, (%rcx,%rax,8)

    incq %r10
    jmp .L_i_loop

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
