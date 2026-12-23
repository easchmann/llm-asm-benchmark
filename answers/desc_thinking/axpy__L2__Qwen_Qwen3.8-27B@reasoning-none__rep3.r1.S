    .text
    .globl axpy
    .type axpy, @function

axpy:
    # System V AMD64 ABI:
    # rdi = n (long)
    # rsi = a (double, passed in xmm0)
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

    # Move 'a' to xmm1 so we can use xmm0 freely if needed, but actually
    # we'll keep 'a' in xmm0 and use other XMM/YMM registers for data.
    # Let's move a to xmm1 for safety, in case we want to use xmm0 for something else.
    # Actually, let's just use ymm registers for the vector part and keep a in xmm0.
    # But we need to make sure we don't clobber xmm0.
    # Let's copy a to xmm1 for the tail loop use, and keep xmm0 as well.
    vmovsd %xmm0, %xmm1  # xmm1 = a (copy for tail loop)

    # Compute how many 8-element chunks we can process
    movq %r12, %r15
    shrq $3, %r15     # r15 = n / 8

    # Pointers for the main loop
    movq %r13, %rbx   # rbx = current x pointer
    movq %r14, %r13   # r13 = current y pointer (reusing r13)

    .Lmain_loop:
    cmpq $0, %r15
    je .Lmain_loop_end

    # Load 8 doubles from x
    vmovdqa 0(%rbx), %ymm0
    # Load 8 doubles from y
    vmovdqa 0(%r13), %ymm2
    # ymm2 = ymm0 * a + ymm2
    vmulpd %xmm0, %ymm0, %ymm0   # ymm0 = x[0:7] * a
    vaddpd %ymm0, %ymm2, %ymm2   # ymm2 = a*x[0:7] + y[0:7]
    # Store result back to y
    vmovdqa %ymm2, 0(%r13)

    # Advance pointers by 64 bytes (8 doubles * 8 bytes)
    addq $64, %rbx
    addq $64, %r13
    decq %r15
    jmp .Lmain_loop

.Lmain_loop_end:
    # Now handle the remaining n % 8 elements
    movq %r12, %rax
    andq $7, %rax     # rax = n % 8

    .Ltail_loop:
    cmpq $0, %rax
    je .Ltail_loop_end

    # Load one double from x
    vmovsd 0(%rbx), %xmm0
    # Multiply by a (in xmm1)
    vmulsd %xmm1, %xmm0, %xmm0   # xmm0 = a * x[i]
    # Add y[i]
    vaddsd %xmm0, 0(%r13), %xmm0  # xmm0 = a*x[i] + y[i]
    # Store back to y[i]
    vmovsd %xmm0, 0(%r13)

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
