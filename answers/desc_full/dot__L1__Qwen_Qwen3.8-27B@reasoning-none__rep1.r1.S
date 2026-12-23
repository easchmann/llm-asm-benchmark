.text
.globl dot
.type dot, @function

dot:
    # System V calling convention:
    # %rdi = n (long)
    # %rsi = x (const double*)
    # %rdx = y (const double*)
    # Return in %xmm0

    # Check if n is 0
    testq   %rdi, %rdi
    je      .Lend

    # Zero out the accumulator: xmm0 = [sum_even, sum_odd]
    xorpd   %xmm0, %xmm0

    # %rax = remaining elements
    movq    %rdi, %rax

    # Main loop: process 2 elements at a time
.Lloop:
    cmpq    $2, %rax
    jl      .Ltail

    # Load 2 doubles from x: xmm2 = [x[i], x[i+1]]
    movapd  (%rsi), %xmm2
    # Load 2 doubles from y: xmm3 = [y[i], y[i+1]]
    movapd  (%rdx), %xmm3

    # Element-wise multiply: xmm2 = [x[i]*y[i], x[i+1]*y[i+1]]
    mulpd   %xmm3, %xmm2

    # Add to accumulator
    addpd   %xmm2, %xmm0

    # Advance pointers by 16 bytes (2 doubles)
    addq    $16, %rsi
    addq    $16, %rdx

    # Decrement remaining by 2
    subq    $2, %rax

    # Loop if more pairs
    cmpq    $2, %rax
    jge     .Lloop

.Ltail:
    # If there's one element left
    testq   %rax, %rax
    je      .Lcombine

    # Process single element (odd index)
    movsd   (%rsi), %xmm2
    movsd   (%rdx), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0       # adds to the lower lane (sum_even)
    # Wait, that's wrong. The single leftover is at index n-1.
    # If n is odd, the leftover index is even (0-indexed: n-1 is even when n is odd? No.)
    # If n=1: index 0 (even) -> should go to lane 0
    # If n=3: indices 0,1 processed, index 2 (even) -> lane 0
    # So the leftover is always at an even index? Let's check:
    # n=1: process 0 pairs, leftover index 0 (even) -> lane 0
    # n=3: process 1 pair (indices 0,1), leftover index 2 (even) -> lane 0
    # n=5: process 2 pairs (indices 0,1,2,3), leftover index 4 (even) -> lane 0
    # Yes! When we process 2 at a time, the leftover (if any) is at an even index.
    # So we should add to lane 0 (lower element) of xmm0.
    # addsd only adds to the lower element, which is correct.

.Lcombine:
    # Now xmm0 = [sum_even_indices, sum_odd_indices]
    # Add the two halves together
    movhlps %xmm0, %xmm2       # xmm2 = [sum_odd, sum_odd] (upper to lower)
    addsd   %xmm2, %xmm0       # xmm0[0] = sum_even + sum_odd

.Lend:
    # Result is in %xmm0 (lower double)
    ret

.size dot, .-dot

.section .note.GNU-stack,"",@progbits
