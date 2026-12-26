    .text
    .globl axpy
    .type axpy, @function

axpy:
    # Arguments:
    #   rdi = n
    #   xmm0 = a
    #   rsi = x
    #   rdx = y

    # Compute full_iters = n / 4
    movq    %rdi, %rax
    shrq    $2, %rax        # rax = n >> 2

    # Remainder = n & 3
    movq    %rdi, %rcx
    andq    $3, %rcx        # rcx = n & 3

    # Initialize offset registers r8 (x) and r9 (y)
    xorl    %r8d, %r8d
    xorl    %r9d, %r9d

    # If full_iters == 0, skip main loop
    testq   %rax, %rax
    jz      .Lremainder

    # Broadcast scalar a to all 4 lanes
    vbroadcastsd %xmm0, %ymm1

.Lloop:
    # Load 4 doubles from x and y
    vmovupd (%rsi,%r8), %ymm2
    vmovupd (%rdx,%r9), %ymm3

    # y += a * x
    vfmadd231pd %ymm2, %ymm1, %ymm3

    # Store result back to y
    vmovupd %ymm3, (%rdx,%r9)

    # Advance offsets by 32 bytes
    addq    $32, %r8
    addq    $32, %r9

    # Decrement loop counter
    decq    %rax
    jnz     .Lloop

    # AVX cleanup to avoid transition penalties
    vzeroupper

.Lremainder:
    # Handle the remainder (0 to 3 elements)
    testq   %rcx, %rcx
    jz      .Ldone

.Lrem_loop:
    # Load scalar from x
    vmovsd  (%rsi,%r8), %xmm2
    # Multiply by a
    vmulsd  %xmm0, %xmm2, %xmm2
    # Add to y
    vaddsd  (%rdx,%r9), %xmm2, %xmm2
    # Store back to y
    vmovsd  %xmm2, (%rdx,%r9)

    # Advance by 8 bytes
    addq    $8, %r8
    addq    $8, %r9

    # Decrement remainder counter
    decq    %rcx
    jnz     .Lrem_loop

.Ldone:
    ret

    .size axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
