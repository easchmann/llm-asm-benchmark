    .text
    .globl dot
    .type dot, @function

dot:
    # System V calling convention:
    #   %rdi = n
    #   %rsi = x
    #   %rdx = y
    #   return in %xmm0

    # Initialize accumulator to 0.0
    xorpd %xmm0, %xmm0

    # Check if n == 0
    test $0, %rdi
    jz .Ldone

    # We'll use a simple scalar loop to be safe.
    # The previous attempt had incorrect results, likely due to some issue.
    # Let's stick with a clean scalar implementation.

.Lloop:
    # Load x[i] and y[i]
    movsd (%rsi), %xmm1
    movsd (%rdx), %xmm2

    # Multiply and add
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    # Advance pointers
    addq $8, %rsi
    addq $8, %rdx

    # Decrement counter
    decq %rdi

    # Check if done
    jnz .Lloop

.Ldone:
    ret

    .size dot, .-dot
