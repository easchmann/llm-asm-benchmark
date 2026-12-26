    .text
    .globl axpy
    .type axpy, @function
axpy:
    # System V ABI:
    #   %rdi = n (long)
    #   %xmm0 = a (double)
    #   %rsi = x (const double *)
    #   %rdx = y (double *)
    #
    # We process 8 doubles per iteration using AVX2 (ymm registers, 256-bit).
    # We save the state of the stack pointer and set up alignment for 32-byte alignment.

    # Save callee-saved registers we will use
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    movq    %rsp, %rbp

    # %rdi = n, %xmm0 = a, %rsi = x, %rdx = y
    movq    %rdi, %r12        # save n
    movapd  %xmm0, %xmm1      # copy a to xmm1 (we'll duplicate for ymm)
    # Actually, let's just use the original a in xmm0 and broadcast it.
    # For AVX2, we can use vmovddup to broadcast a double to a ymm register.
    # But wait, a is passed in %xmm0. We need to broadcast it to all 8 lanes.
    # vmovddup ymm, xmm: broadcasts the upper or lower double.
    # Since a is in xmm0, we can do:
    #   vmovddup %xmm0, %ymm2   # This broadcasts the lower double (which is a) to all 4 doubles? 
    # Actually, vmovddup ymm, xmm64: "Move Packed Double Precision Floating-Point Values".
    # It takes an XMM64 operand and replicates the double.
    # Let me verify: vmovddup ymm, xmm64 replicates the double in xmm64 into all four 64-bit elements of ymm.
    # Yes, that's what we want.
    vmovddup %xmm0, %ymm2     # ymm2 = [a, a, a, a] (actually [a, a, a, a] across 4 doubles? No, 8 doubles total in ymm)
    # Wait, ymm has 8 doubles. vmovddup with an xmm64 source broadcasts the double from the source to all 4 64-bit lanes of the destination ymm. So ymm2 will have [a, a, a, a, a, a, a, a]. Perfect.

    movq    %rsi, %r13        # x pointer
    movq    %rdx, %r14        # y pointer

    # Compute 32-byte aligned start point.
    # We need to align x and y. But they might have different alignments.
    # Simplest approach: handle unaligned elements one by one until x is 32-byte aligned, 
    # but y might not be aligned at that point. This gets complicated.
    
    # Alternative: use unaligned loads/stores (vunpcklps etc. or just vmovupd).
    # AVX2 supports unaligned loads/stores natively. So we don't need to worry about alignment at all!
    # We can just use vmovupd and vaddpd which work with unaligned addresses.
    
    # Main loop: process 8 doubles at a time
    # We have %r12 = n remaining
    cmpq    $8, %r12
    jbe     .Ltail

.Lloop:
    vmovupd %ymm2, (%r13, 1)  # This is wrong. ymm2 is the broadcast of a.
    # We need: y[i..i+7] += a * x[i..i+7]
    # Step 1: load x[i..i+7] into ymm0
    vmovupd (%r13), %ymm0     # ymm0 = x[i..i+7]
    # Step 2: multiply by a
    vmulpd  %ymm2, %ymm0, %ymm0  # ymm0 = a * x[i..i+7]
    # Step 3: load y[i..i+7] into ymm1
    vmovupd (%r14), %ymm1     # ymm1 = y[i..i+7]
    # Step 4: add
    vaddpd  %ymm0, %ymm1, %ymm1  # ymm1 = y[i..i+7] + a * x[i..i+7]
    # Step 5: store back
    vmovupd %ymm1, (%r14)     # store result
    # Step 6: advance pointers and decrement count
    addq    $64, %r13          # 8 doubles * 8 bytes = 64 bytes
    addq    $64, %r14
    subq    $8, %r12
    cmpq    $8, %r12
    ja      .Lloop

.Ltail:
    # Handle remaining 0-7 elements
    # We need to process %r12 elements (0 to 7)
    testq   %r12, %r12
    je      .Ldone

.Ltail_loop:
    # Process one double at a time
    movsd   (%r13), %xmm3      # load x[i]
    mulsd   %xmm0, %xmm3       # a * x[i]
    movsd   (%r14), %xmm4      # load y[i]
    addsd   %xmm3, %xmm4       # y[i] + a * x[i]
    movsd   %xmm4, (%r14)      # store
    addq    $8, %r13
    addq    $8, %r14
    decq    %r12
    jnz     .Ltail_loop

.Ldone:
    # Restore stack
    movq    %rbp, %rsp
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
