    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    # We will use:
    # r8: remaining count
    # r9: current pointer
    # xmm0: accumulator (low double)
    # xmm1: scratch
    # xmm2: scratch
    # 
    # Strategy:
    # 1. Process pairs of doubles using SSE2 (mulpd, addpd) to accumulate into xmm0.
    #    This effectively sums squares into both lanes of xmm0.
    # 2. Handle any single remaining element with scalar instructions.
    # 3. Horizontally sum the two lanes of xmm0 (xmm0[1] + xmm0[0]).
    # 4. Take the square root.
    
    movq    %rdi, %r8      # r8 = n
    movq    %rsi, %r9      # r9 = x

    # Initialize accumulator to 0.0
    xorpd   %xmm0, %xmm0

    # Main loop: process 2 elements at a time
    # Condition: r8 >= 2
.Lmain_loop:
    cmpq    $2, %r8
    jb      .Lmain_loop_end

    # Load 2 doubles from x[i], x[i+1]
    movupd  (%r9), %xmm1

    # Square them: xmm1 = xmm1 * xmm1
    mulpd   %xmm1, %xmm1

    # Accumulate: xmm0 = xmm0 + xmm1
    # Both lanes accumulate sums of squares
    addpd   %xmm1, %xmm0

    # Advance pointer by 16 bytes (2 * 8)
    addq    $16, %r9

    # Decrement count by 2
    subq    $2, %r8

    jmp     .Lmain_loop

.Lmain_loop_end:
    # Check if there is 1 remaining element
    testq   $1, %r8
    jz      .Lhoriz_sum

    # Process the single remaining element
    # Load x[n-1]
    movsd   (%r9), %xmm1

    # Square it
    mulsd   %xmm1, %xmm1

    # Add to the low lane of xmm0
    # Note: The low lane of xmm0 has been accumulating the sum of squares for indices 0, 2, 4...
    # The high lane has been accumulating the sum of squares for indices 1, 3, 5...
    # If n is odd, the last element is at an even index (0-based), so it adds to the low lane.
    addsd   %xmm1, %xmm0

.Lhoriz_sum:
    # Now xmm0[0] contains sum of squares for even indices (and the last one if odd)
    # xmm0[1] contains sum of squares for odd indices
    # We need the total sum: S = xmm0[0] + xmm0[1]
    
    # Move high double to xmm1 using shufpd
    # shufpd xmm1, xmm0, xmm0 with immediate 0x1 selects:
    # dest[0] = src[1], dest[1] = src[1]
    shufpd  $0x1, %xmm0, %xmm1
    
    # Add low and high: xmm1[0] = xmm1[0] + xmm0[0] = xmm0[1] + xmm0[0]
    addsd   %xmm0, %xmm1
    
    # Move result back to xmm0 for return
    movsd   %xmm1, %xmm0

    # Compute square root
    sqrtsd  %xmm0, %xmm0

    ret

    .size nrm2, .-nrm2
