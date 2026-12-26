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

    # Initialize accumulator to 0.0
    pxor    %xmm0, %xmm0

    # Loop
.Lloop:
    testq   %rdi, %rdi
    jle     .Ldone

    # Load x[i]
    movsd   (%rsi), %xmm1

    # Square it
    mulsd   %xmm1, %xmm1

    # Add to accumulator
    addsd   %xmm1, %xmm0

    # Advance pointer to next double (8 bytes)
    addq    $8, %rsi

    # Decrement counter
    decq    %rdi

    jmp     .Lloop

.Ldone:
    # Take square root
    sqrtsd  %xmm0, %xmm0

    ret

    .size   nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
