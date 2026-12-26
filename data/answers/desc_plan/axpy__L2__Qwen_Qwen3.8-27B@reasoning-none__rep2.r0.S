    .text
    .globl axpy
    .type axpy, @function
axpy:
    # System V calling convention:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (const double *)
    # rdx = y (double *)

    # Save callee-saved registers we will use
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp

    # Save arguments to stable registers
    movq    %rdi, %r14          # r14 = n
    movq    %rsi, %r12          # r12 = x pointer
    movq    %rdx, %r13          # r13 = y pointer
    # xmm0 = a (scalar double)

    # Broadcast a to all lanes of ymm12
    # a is in xmm0. We need to broadcast the lower 64 bits to all 4 64-bit lanes.
    # Use vmovddup to duplicate the lower double to the other three lanes in a 128-bit register,
    # then expand to 256-bit.
    # Actually, let's use vbroadcastsd. But we need a memory address or use another trick.
    # Let's store a to a temporary memory location on the stack, or use a different approach.
    # Simpler: use vmovq to move the lower 64 bits, then vmovddup for 128-bit, then extend.
    # Or just use scalar multiply in the vector context? No, we want vector.
    
    # Let's use: 
    #   vmovq  xmm12, xmm0     # lower 64 bits of a into xmm12
    #   vmovddup xmm12, xmm12  # replicate lower double to all 4 32-bit... no, to 2 doubles in 128 bits
    # Wait, vmovddup duplicates the lower double of a 128-bit register to the upper double.
    # So after vmovq xmm12, xmm0, xmm12 has [a, 0]. 
    # vmovddup xmm12, xmm12 gives [a, a] in 128 bits.
    # Then we need to get this to 256 bits with [a, a, a, a].
    # Use vinsertf128 ymm12, ymm12, xmm12, 1? Or just vpmovsxdw? No.
    # Let's try: vmovddup ymm12, xmm12? No, the 256-bit vmovddup duplicates the lower 128 bits to upper.
    # So: 
    #   vmovq   ymm12, xmm0    # ymm12 = [a, 0, 0, 0] (lower 64 bits)
    #   vmovddup ymm12, ymm12  # ymm12 = [a, a, a, a]? 
    # Let me check: vmovddup (SSE2) on 128-bit: duplicates the low 64-bit double to high 64-bit.
    # In AVX 256-bit: vmovddup ymm, xmm/ymmmem duplicates the low 64-bit to all four 64-bit lanes.
    # So yes: vmovddup ymm12, [something with a in low 64 bits] gives [a, a, a, a].
    
    vmovq   ymm12, xmm0         # ymm12 lower 64 bits = a
    vmovddup ymm12, ymm12       # ymm12 = [a, a, a, a]
    
    # Now r12 = x, r13 = y, r14 = n, ymm12 = broadcasted a

    # Compute main loop iteration count: n / 4
    # Handle remainder: n % 4
    # Let's do: n_div4 = n >> 2 (since 4 is power of 2)
    # remainder = n & 3
    movq    %r14, %r15
    shrq    $2, %r15            # r15 = n / 4
    andq    $3, %r14            # r14 = n % 4 (remainder)

    # Main vector loop: process 4 doubles at a time
    # Loop count in r15
    .Lmain_loop:
    cmpq    $0, %r15
    je      .Lmain_loop_done
    vmovupd ymm13, (%r12)       # load 4 doubles from x
    vmovupd ymm14, (%r13)       # load 4 doubles from y
    vmulpd  ymm13, ymm13, ymm12 # ymm13 = a * x
    vaddpd  ymm14, ymm14, ymm13 # ymm14 = y + a*x
    vmovupd (%r13), ymm14       # store result to y
    addq    $32, %r12           # x += 32
    addq    $32, %r13           # y += 32
    decq    %r15
    jmp     .Lmain_loop

.Lmain_loop_done:
    # Handle remainder (r14 elements, 0 to 3)
    .Lremainder_loop:
    cmpq    $0, %r14
    je      .Lremainder_done
    movsd   xmm13, (%r12)       # load x[i]
    mulsd   xmm13, xmm0         # xmm13 = a * x[i]
    addsd   xmm13, (%r13)       # xmm13 = a*x[i] + y[i]  (addsd with memory: xmm13 += [r13])
    movsd   (%r13), xmm13       # store y[i] = result
    addq    $8, %r12            # x += 8
    addq    $8, %r13            # y += 8
    decq    %r14
    jmp     .Lremainder_loop

.Lremainder_done:
    # Restore callee-saved registers
    movq    %rbp, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size axpy, .-axpy
