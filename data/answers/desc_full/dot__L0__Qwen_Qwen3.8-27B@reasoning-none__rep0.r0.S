    .section .text
    .globl dot
    .type dot, @function

dot:
    # Arguments:
    #   %rdi = n
    #   %rsi = x
    #   %rdx = y
    # Return in %xmm0

    # If n is 0, return 0.0 (though spec says n >= 1)
    testq %rdi, %rdi
    jle .Ldone

    # We will accumulate the result in %xmm0
    # Let's use a simple scalar loop for correctness and simplicity,
    # or we can use a slightly more optimized approach.
    # Given the constraints and to keep it straightforward and correct,
    # let's do a scalar SSE2 loop.

    # Initialize accumulator
    xorpd %xmm0, %xmm0

    # Loop index in %rcx
    # We need to load x[i] and y[i], multiply, and add to accumulator.

    # Pointers: %rsi for x, %rdx for y
    # Each element is 8 bytes (double)

.Lloop:
    # Load x[i]
    movsd (%rsi), %xmm1
    # Load y[i]
    movsd (%rdx), %xmm2
    # Multiply
    mulsd %xmm2, %xmm1
    # Add to accumulator
    addsd %xmm1, %xmm0

    # Increment pointers
    addq $8, %rsi
    addq $8, %rdx

    # Decrement counter
    decq %rdi
    # Check if done
    jne .Lloop

    # Done
.Ldone:
    ret

    .size dot, .-dot
