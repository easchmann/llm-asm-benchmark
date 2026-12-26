    .file   "nrm2.s"
    .text
    .globl  nrm2
    .type   nrm2, @function

nrm2:
    # double nrm2(long n, const double *x)
    # System V AMD64 calling convention:
    #   rdi = n (long)
    #   rsi = x (pointer to double)
    # Return value in xmm0

    # Save n in rcx (loop counter)
    # rsi = x pointer
    # xmm0 = accumulator for sum of squares

    # We'll use a simple scalar loop:
    # Load each double, square it, add to accumulator
    # At the end, take sqrt

    # Use rcx as loop counter
    # rsi as pointer to current element

    # Initialize accumulator to 0.0
    xorps   xmm0, xmm0

    # Loop
.Lloop:
    test    rdi, rdi
    jle     .Ldone

    # Load x[i]
    movsd   xmm1, (rsi)

    # Square it
    mulsd   xmm1, xmm1

    # Add to accumulator
    addsd   xmm0, xmm1

    # Advance pointer to next double (8 bytes)
    add     rsi, 8

    # Decrement counter
    dec     rdi

    jmp     .Lloop

.Ldone:
    # Take square root
    sqrtsd  xmm0, xmm0

    ret

    .size   nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
