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
    # r13 is already x, but we need y pointer too. Let me reorganize.
    # Actually, r13 = x, r14 = y. Let's use rbx for x pointer and r14 for y pointer.
    # We need to keep original x in r13? No, we just need current pointers.
    # Let's use rbx for x current, r14 for y current.
    # But we need to be careful: r14 was y. Let me just use:
    # rbx = x pointer, r14 = y pointer. r13 no longer needed after this.

    # Actually, let me redo the register allocation more carefully:
    # r12 = n
    # ymm1 = a (broadcast)
    # rbx = current x pointer
    # r14 = current y pointer
    # r15 = number of 4-element chunks

    movq %r13, %rbx   # rbx = x
    # r14 is already y

    .Lmain_loop:
    cmpq $0, %r15
    je .Lmain_loop_end

    # Load 4 doubles from x
    vmovdqu 0(%rbx), %ymm0
    # Load 4 doubles from y
    vmovdqu 0(%r14), %ymm2
    # ymm2 = ymm0 * ymm1 + ymm2
    vmulpd %ymm1, %ymm0, %ymm0   # ymm0 = x[0:3] * a
    vaddpd %ymm0, %ymm2, %ymm2   # ymm2 = a*x[0:3] + y[0:3]
    # Store result back to y
    vmovdqu %ymm2, 0(%r14)

    # Advance pointers by 32 bytes (4 doubles * 8 bytes)
    addq $32, %rbx
    addq $32, %r14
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
    # Multiply by a (in ymm1, but we only need the low double in xmm1)
    # We can use ymm1's low part, or just use the original xmm0
    # Let's use the fact that a was in xmm0 originally, but we overwrote xmm0 with vmovdqu.
    # We still have a in ymm1. Let's extract or just use movsd from ymm1 won't work directly.
    # Actually, we can use: the scalar a is in the low 64 bits of ymm1.
    # We can do: vmovsd ymm1, %xmm3 to get just a, or we can save a before.
    # Let me save a to xmm3 at the beginning.
    
    # Actually, I'll fix this by saving a to xmm3 at the start.
    # But I'm in the tail loop now. Let me restructure.
    
    # For simplicity, let me just use the fact that we can broadcast or use xmm1.
    # Since ymm1 has a in all 4 lanes, xmm1 (the low 64 bits) also has a.
    # So we can do:
    # vmovsd %xmm1, %xmm3  -- no, that's not right syntax.
    # Actually, in AVX, xmm1 and ymm1 share the same storage for the low part.
    # So %xmm1 contains a in the low double.
    
    # Let me just use mulsd with xmm1:
    mulsd %xmm1, %xmm2       # xmm2 = a * x[i]  (using low double of ymm1)
    # Add y[i]
    addsd 0(%r14), %xmm2     # xmm2 = a*x[i] + y[i]
    # Store back to y[i]
    movsd %xmm2, 0(%r14)

    addq $8, %rbx
    addq $8, %r14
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
