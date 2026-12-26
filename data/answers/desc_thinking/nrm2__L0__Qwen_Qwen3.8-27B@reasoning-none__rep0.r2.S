    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # nrm2(long n, const double *x)
    # Arguments (System V):
    #   rdi = n
    #   rsi = x
    # Return value in xmm0

    # Initialize accumulator to 0.0
    xorpd xmm0, xmm0

    # rdi = n, rsi = x
.Lloop:
    # Load x[i]
    movsd xmm1, (rsi)
    # Multiply xmm1 * xmm1
    mulsd xmm1, xmm1
    # Add to accumulator
    addsd xmm0, xmm1
    # Advance pointer
    addq $8, rsi
    # Decrement counter
    decq rdi
    # Check if done
    jnz .Lloop

    # Compute sqrt
    sqrtsd xmm0, xmm0

    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
