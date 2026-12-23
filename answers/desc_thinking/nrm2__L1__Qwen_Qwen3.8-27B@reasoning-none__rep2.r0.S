    .file   "nrm2.s"
    .text
    .globl  nrm2
    .type   nrm2, @function

nrm2:
    # Arguments:
    #   %rdi = n
    #   %rsi = x (pointer to double array)
    # Return: xmm0 = sqrt of sum of squares

    # Handle small n cases separately, or just loop.
    # Let's use a simple loop for correctness first.

    mov     %rdi, %r12          # r12 = n
    mov     %rsi, %r13          # r13 = x pointer

    # s = 0.0
    xorps   %xmm0, %xmm0        # xmm0 = 0.0 (s)

    test    %r12, %r12
    jle     .Lend_loop          # if n <= 0 (shouldn't happen per spec, but safe)

.Lloop:
    # Load x[i]
    movsd   (%r13), %xmm1       # xmm1 = x[i]

    # Multiply x[i] * x[i]
    mulsd   %xmm1, %xmm1        # xmm1 = x[i] * x[i]

    # Add to s
    addsd   %xmm1, %xmm0        # s += x[i]*x[i]

    # Increment pointer and decrement counter
    addq    $8, %r13
    decq    %r12
    jnz     .Lloop

.Lend_loop:
    # Compute sqrt(s)
    sqrtsd  %xmm0, %xmm0        # xmm0 = sqrt(s)

    ret

    .size   nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
