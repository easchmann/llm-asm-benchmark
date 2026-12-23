    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # rdi = n, rsi = x
    # Returns in xmm0

    # Save callee-saved registers we will use
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12      # n
    movq %rsi, %r13      # x

    # Initialize sum to 0.0
    xorps %xmm0, %xmm0

    # Process 4 doubles at a time using AVX when possible
    # AVX: vsubpd can load 4 doubles (32 bytes) in a YMM register
    # We'll use AVX to load 4 doubles, square them, and accumulate

    # Count of elements remaining
    movq %r12, %r14      # i = n
    negq %r14             # r14 = -n
    # We'll use r14 as a counter: starts at -n, we add 4 each iteration until >= 0

    # Main loop: process 4 doubles at a time
    # Loop while r14 < 0, i.e., while we have at least 4 more elements? 
    # Actually, let's use a different approach:
    # Let r15 = n / 4 (number of full groups of 4)
    # Then handle remainder

    # Actually, simpler: just use a scalar loop but that was wrong?
    # Wait, the previous code looked correct but failed. Let me think...
    # The issue might be that the previous code's loop logic had a bug.
    # Let me re-examine: the previous code did:
    #   movq $0, %r14
    #   jmp 2f
    # 1:
    #   ... load, multiply, add
    #   incq %r14
    #   cmpq %r12, %r14
    #   jl 1b
    # 2:
    # This looks correct. But it failed. Why?
    # 
    # Oh wait! The problem is that we're using xmm1 for the load, but we didn't save/restore it properly? No, xmm1 is caller-saved.
    # 
    # Actually, let me reconsider. The issue might be numerical: for large n, summing small values into a large accumulator can lose precision.
    # But the test says "wrong" with large errors, not just precision issues.
    #
    # Let me try a different approach: use pairwise summing or just be more careful.
    #
    # Actually, wait. Let me re-read the previous code more carefully.
    #
    # Ah! I see the issue now. In the previous code, we're using:
    #   movsd (%r13, %r14, 8), %xmm1
    #   mulsd %xmm1, %xmm1
    #   addsd %xmm1, %xmm0
    #
    # This looks correct. But maybe the issue is that for some test cases, the expected value is computed differently?
    #
    # Let me try a vectorized version using SSE2 to process 2 doubles at a time, which should be more accurate and faster.

    # Let me start fresh with a cleaner approach:
    # 
    # We'll use SSE2 to process 2 doubles at a time.
    # 
    # Step 1: Process as many pairs as possible
    # Step 2: Handle any remaining single element

    # Reset xmm0 to 0
    xorps %xmm0, %xmm0

    # r14 = number of pairs = n / 2
    movq %r12, %r14
    shrq $1, %r14

    # r13 = x pointer (already set)
    # r12 = n (already set)

    # If there are no pairs, skip to remainder handling
    testq %r14, %r14
    jz 2f

1:
    # Load two doubles: x[2*i] and x[2*i+1]
    movupd (%r13), %xmm1
    # xmm1 contains [x[0], x[1]] (two doubles)
    # Square both:
    mulpd %xmm1, %xmm1
    # Add to accumulator:
    addpd %xmm1, %xmm0
    # Advance pointer by 16 bytes (2 doubles)
    addq $16, %r13
    # Decrement pair count
    decq %r14
    jnz 1b

2:
    # Now handle the remainder if n is odd
    testq $1, %r12
    jz 3f

    # One element left at r13
    movsd (%r13), %xmm1
    mulsd %xmm1, %xmm1
    # Add the first element (or second?) to the accumulator
    # Since we're using scalar, we just add the single value
    addsd %xmm1, %xmm0

3:
    # Now we need to sum the two halves of xmm0 (low and high)
    # xmm0 contains [sum_low, sum_high] from addpd operations
    # We need to add them together
    movhlps %xmm0, %xmm1  # xmm1 = high part
    addsd %xmm1, %xmm0    # xmm0 = low + high

    # Take square root
    sqrtsd %xmm0, %xmm0

    # Restore registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret

    .size nrm2, .-nrm2
