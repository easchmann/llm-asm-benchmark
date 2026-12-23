    .text
    .globl axpy
    .type axpy, @function

axpy:
    # System V AMD64 ABI:
    # rdi = n (long)
    # xmm0 = a (double)
    # rdx = x (const double *)
    # rcx = y (double *)
    #
    # We need to compute: y[i] = a * x[i] + y[i] for i = 0..n-1

    # Save caller-saved registers we will use
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Load n into a register
    movq %rdi, %r12   # r12 = n
    movq %rdx, %r13   # r13 = x
    movq %rcx, %r14   # r14 = y
    # a is in xmm0

    # Copy a to ymm1 for use in loops (broadcast the double to all lanes)
    vbroadcastsd %xmm0, %ymm1  # ymm1 = a (broadcast to 4 doubles)

    # Compute how many 4-element chunks we can process
    movq %r12, %r15
    shrq $2, %r15     # r15 = n / 4

    # Pointers for the main loop
    movq %r13, %rbx   # rbx = current x pointer
    movq %r14, %r13   # r13 = current y pointer (reusing r13)

    .Lmain_loop:
    cmpq $0, %r15
    je .Lmain_loop_end

    # Load 4 doubles from x
    vmovdqa 0(%rbx), %xmm0
    # Load 4 doubles from y
    vmovdqa 0(%r13), %xmm2
    # xmm2 = xmm0 * a + xmm2
    vmulpd %xmm1, %xmm0, %xmm0   # xmm0 = x[0:3] * a (a already in xmm1 as 4 doubles)
    vaddpd %xmm0, %xmm2, %xmm2   # xmm2 = a*x[0:3] + y[0:3]
    # Store result back to y
    vmovdqa %xmm2, 0(%r13)

    # Advance pointers by 32 bytes (4 doubles * 8 bytes)
    addq $32, %rbx
    addq $32, %r13
    decq %r15
    jmp .Lmain_loop

.Lmain_loop_end:
    # Now handle the remaining n % 4 elements
    movq %r12, %rax
    andq $3, %rax     # rax = n % 4

    .Ltail_loop:
    cmpq $0, %rax
    je .Ltail_loop_end

    # Load one double from x
    movsd 0(%rbx), %xmm2
    # Multiply by a (in xmm1, which has a in all lanes, but we only need the low one)
    mulsd %xmm1, %xmm2       # xmm2 = a * x[i]
    # Add y[i]
    addsd 0(%r13), %xmm2     # xmm2 = a*x[i] + y[i]
    # Store back to y[i]
    movsd %xmm2, 0(%r13)

    addq $8, %rbx
    addq $8, %r13
    decq %rax
    jmp .Ltail_loop

.Ltail_loop_end:
    # Restore registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size axpy, .-axpy
