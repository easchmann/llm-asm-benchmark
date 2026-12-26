    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # nrm2(long n, const double *x)
    # Arguments:
    #   rdi = n
    #   rsi = x
    # Return value in xmm0
    #
    # We compute sum of squares and take sqrt.
    #
    # System V ABI:
    #   rdi = n
    #   rsi = x
    #
    # We'll use SSE2 for loading and multiplication.
    #
    # Strategy:
    #   - Loop through x[0..n-1], accumulate sum of squares in xmm0.
    #   - Finally, sqrt.
    #
    # We need to be careful: the loop can be vectorized, but let's keep it simple
    # with a scalar loop for clarity and correctness. However, the problem allows
    # SSE/AVX. Let me write a reasonably efficient version.
    #
    # Actually, let me use a simple scalar loop with SSE2.

    # Save callee-saved registers if we use them. We'll use rax, rcx, and maybe rbx.
    # Let's use:
    #   rdi = n (will be decremented)
    #   rsi = x pointer (will be advanced)
    #   xmm0 = accumulator (sum of squares)
    #
    # We need a loop counter. Let's use rdi as the counter, and rsi as the pointer.

    # Set up:
    #   Set xmm0 = 0.0
    #   Use rdi as counter (n), rsi as pointer to x.

    # Check if n == 0, but problem says n >= 1, so we don't need to handle 0.

    # Initialize accumulator to 0
    xorps xmm0, xmm0

    # rdi = n, rsi = x
    # Loop:
    #   for (i = 0; i < n; i++)
    #       s += x[i] * x[i]

    # We'll use a counter in rcx or just decrement rdi.
    # Let's use rdi as the remaining count.

    # Move n to a local register, say r10 or just use rdi directly.
    # Actually, rdi holds n. We'll decrement it.

    # Let's use:
    #   rsi = current pointer
    #   rdi = remaining count
    #   xmm0 = accumulator

    # Main loop:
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

    # Now compute sqrt
    sqrtsd xmm0, xmm0

    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
