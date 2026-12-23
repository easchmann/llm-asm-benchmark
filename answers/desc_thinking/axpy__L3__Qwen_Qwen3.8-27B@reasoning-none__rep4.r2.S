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

    # Save callee-saved registers we will use
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    movq    %rsp, %rbp

    # %rdi = n, %xmm0 = a, %rsi = x, %rdx = y
    movq    %rdi, %r12        # save n
    movq    %rsi, %r13        # x pointer
    movq    %rdx, %r14        # y pointer

    # Broadcast a (in %xmm0) to all 8 lanes of a ymm register using AVX
    # vmovddup ymm, xmm64: replicate the lower double of xmm64 to all 4 lanes
    # Actually, for AVX, vmovddup ymm, xmm64 replicates the double to all 4 64-bit lanes of ymm (8 doubles total)
    vmovddup %xmm0, %ymm1     # ymm1 = [a, a, a, a, a, a, a, a]

    # Main loop: process 8 doubles at a time
    # We have %r12 = n remaining
    cmpq    $8, %r12
    jbe     .Ltail

.Lloop:
    # We need: y[i..i+7] += a * x[i..i+7]
    # Step 1: load x[i..i+7] into ymm0
    vmovupd (%r13), %ymm0     # ymm0 = x[i..i+7]
    # Step 2: multiply by a
    vmulpd  %ymm1, %ymm0, %ymm0  # ymm0 = a * x[i..i+7]
    # Step 3: load y[i..i+7] into ymm2
    vmovupd (%r14), %ymm2     # ymm2 = y[i..i+7]
    # Step 4: add
    vaddpd  %ymm0, %ymm2, %ymm2  # ymm2 = y[i..i+7] + a * x[i..i+7]
    # Step 5: store back
    vmovupd %ymm2, (%r14)     # store result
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
