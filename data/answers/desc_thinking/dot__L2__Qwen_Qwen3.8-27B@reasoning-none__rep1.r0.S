.text
.globl dot
.type dot, @function
dot:
    # Arguments per System V ABI:
    #   %rdi = n
    #   %rsi = x
    #   %rdx = y
    #
    # Return value in %xmm0 (double)
    #
    # We compute the dot product of two vectors of length n.
    #
    # Strategy:
    #   - Initialize accumulator to 0.0
    #   - Loop through elements, accumulating x[i] * y[i]
    #   - For efficiency, we can use multiple accumulators to reduce
    #     dependency chains, but a simple scalar loop is fine too.
    #   - Let's use 4 accumulators to allow ILP.

    # Save callee-saved registers we plan to use
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14        # r14 = n
    movq    %rsi, %r15        # r15 = x
    movq    %rdx, %r12        # r12 = y

    # Initialize four accumulators to 0.0
    xorps   %xmm0, %xmm0      # acc0 = 0.0
    xorps   %xmm1, %xmm1      # acc1 = 0.0
    xorps   %xmm2, %xmm2      # acc2 = 0.0
    xorps   %xmm3, %xmm3      # acc3 = 0.0

    # We'll process 4 elements at a time to keep 4 accumulators busy.
    # Actually, let's think about this more carefully.
    # If we process 4 elements at a time, we load x[0..3] and y[0..3],
    # compute 4 products, and add to 4 different accumulators.
    # But that's not really using the accumulators well.

    # Better approach: process elements in a loop, rotating through
    # the 4 accumulators. Each iteration handles one element.
    # But that has a dependency chain of length 4 before we can reuse an acc.

    # Alternative: unroll the loop by 4, and use 4 accumulators.
    # Each group of 4 iterations contributes to one accumulator.
    # Hmm, let me think again.

    # Simplest good approach:
    # Use a loop that processes 4 elements at a time.
    # For each group of 4, we load 4 doubles from x and 4 from y.
    # We compute 4 products and add them all to a single accumulator.
    # But that serializes the additions.

    # Let's use this approach:
    # - Have 4 accumulators: acc0, acc1, acc2, acc3
    # - Process 4 elements per iteration
    # - Element i goes to acc[i % 4]
    # - This way, additions to different accumulators are independent

    # Actually, let me reconsider. The simplest efficient approach:
    # Unroll by 4. For each iteration, process 4 elements.
    # Use 4 separate accumulators, one per element position.
    # At the end, sum up the 4 accumulators.

    # But wait - we need to handle the case where n is not a multiple of 4.

    # Let me restructure:
    # 1. Handle the main loop in groups of 4
    # 2. Handle remaining 0-3 elements

    # Let's use register indices:
    # %r13 = loop counter (number of elements processed so far, in groups)
    # Actually, let's just use the remaining count.

    # Move pointers to general purpose registers
    # r15 = x, r12 = y, r14 = n

    # We'll use:
    # %rax = temporary for loading
    # Actually, let's be careful with clobbers.

    # Let me use a cleaner approach with the remaining count in %r13.

    movq    %r14, %r13        # r13 = remaining count

    # Main loop: process 4 at a time while remaining >= 4
1:
    cmpq    $4, %r13
    jl      2f                # if remaining < 4, go to tail

    # Load 4 doubles from x: x[0], x[1], x[2], x[3]
    # We'll use movapd for aligned or movupd for unaligned.
    # Since we don't know alignment, use movupd.
    # Actually, let's just load them one by one with movsd.

    # Load x[0], x[1], x[2], x[3]
    movsd   (%r15), %xmm4     # x[0]
    movsd   8(%r15), %xmm5    # x[1]
    movsd   16(%r15), %xmm6   # x[2]
    movsd   24(%r15), %xmm7   # x[3]

    # Load y[0], y[1], y[2], y[3]
    movsd   (%r12), %xmm8     # y[0]
    movsd   8(%r12), %xmm9    # y[1]
    movsd   16(%r12), %xmm10  # y[2]
    movsd   24(%r12), %xmm11  # y[3]

    # Compute products
    mulsd   %xmm8, %xmm4      # xmm4 = x[0] * y[0]
    mulsd   %xmm9, %xmm5      # xmm5 = x[1] * y[1]
    mulsd   %xmm10, %xmm6     # xmm6 = x[2] * y[2]
    mulsd   %xmm11, %xmm7     # xmm7 = x[3] * y[3]

    # Add to respective accumulators
    addsd   %xmm4, %xmm0      # acc0 += x[0]*y[0]
    addsd   %xmm5, %xmm1      # acc1 += x[1]*y[1]
    addsd   %xmm6, %xmm2      # acc2 += x[2]*y[2]
    addsd   %xmm7, %xmm3      # acc3 += x[3]*y[3]

    # Advance pointers
    addq    $32, %r15         # x += 4 * 8 bytes
    addq    $32, %r12         # y += 4 * 8 bytes
    subq    $4, %r13          # remaining -= 4

    jmp     1b

2:
    # Tail: handle remaining 1, 2, or 3 elements
    # We need to know which accumulator to use for each.
    # Let's track how many we've done in the main loop.
    # Actually, we can just continue with a simple loop for the tail.

    # For simplicity, let's just do a scalar loop for the remaining elements.
    # We'll add to acc0 for the first remaining, acc1 for the second, etc.
    # But we need to know the offset. Let's just accumulate into acc0 for simplicity
    # in the tail, since there are at most 3 elements.

3:
    testq   %r13, %r13
    jz      4f                # if no more, done

    # Load x[0]
    movsd   (%r15), %xmm4
    # Load y[0]
    movsd   (%r12), %xmm8
    # Multiply
    mulsd   %xmm8, %xmm4
    # Add to acc0
    addsd   %xmm4, %xmm0

    addq    $8, %r15
    addq    $8, %r12
    decq    %r13
    jmp     3b

4:
    # Sum up the four accumulators: acc0 + acc1 + acc2 + acc3
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0

    # Result is in %xmm0

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp

    ret

.size dot, .-dot
