    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # System V calling convention:
    # %rdi = n (long)
    # %rsi = x (const double *)
    # Return value in %xmm0

    # We need to compute s = sum of x[i]^2, then sqrt(s)
    # Loop through n doubles, accumulate sum of squares
    # Use SSE2 for 2 doubles at a time

    # Check if n is 0 (though problem says n >= 1, handle gracefully)
    # Actually n >= 1 so we can skip this check, but let's be safe
    test %rdi, %rdi
    je .Lret_zero

    # We'll process elements 2 at a time using SSE2
    # %xmm0 = accumulator for sum
    pxor %xmm0, %xmm0

    # Save n
    movq %rdi, %rcx    # %rcx = n (counter)

    # We need to loop. Let's do unrolling: process 2 elements per iteration
    # But we need to handle the case where n is odd

    # Actually, let's just do a simple loop processing 1 element at a time first
    # for correctness, then optimize if needed.
    # Better: process 2 at a time when possible.

    # Let's do: while n >= 2, process 2 elements; then handle remaining 1 if any

    # Actually, simpler approach: loop with SSE2 processing 2 doubles at a time
    # When n is even, we do n/2 iterations of 2
    # When n is odd, we do (n-1)/2 iterations of 2, then 1 more

    # Let me think of a cleaner approach:
    # Load 2 doubles, compute squares, add to accumulator, repeat.

    # %rcx = remaining count
    # %rsi = pointer to current position

.L_loop_start:
    cmpq $2, %rcx
    jl .L_tail       # if n < 2, go to tail

    # Load 2 doubles from %rsi
    movupd %xmm1, (%rsi)       # load x[0], x[1]
    # Compute x[0]^2 + x[1]^2
    mulpd  %xmm1, %xmm1        # x[0]^2, x[1]^2
    addpd  %xmm1, %xmm0        # accumulate

    addq   $16, %rsi            # advance pointer by 2 doubles (16 bytes)
    subq   $2, %rcx             # decrement counter by 2
    jmp    .L_loop_start

.L_tail:
    # Handle remaining 0 or 1 elements
    test %rcx, %rcx
    je .L_done

    # One element left
    movsd  %xmm1, (%rsi)
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    # Note: addsd only adds low double, but that's fine since we only have 1 element left
    # Actually, we should be careful. If we use addsd, only the low 64 bits are affected.
    # But our accumulator might have garbage in high 64 bits from addpd. Let me reconsider.

    # Better approach: use scalar operations for the tail, but we need to make sure
    # the accumulator is correct. Let me restructure.

    # Actually, let me use a different strategy. Use scalar for everything to avoid
    # complexity with mixed SIMD/scalar accumulation. But that's slower.

    # Alternative: use movhpd/movlpd or just use SSE2 properly.
    # Let me just do the tail with scalar and fix up.

    # The issue: after addpd, %xmm0 has both halves updated. When we do addsd %xmm1, %xmm0,
    # only the low half is updated. The high half retains whatever was there from previous addpd.
    # But since we're adding one element, we want to add it to the total.
    # The total is spread across both halves of %xmm0 after addpd operations.
    # So we need to sum the two halves first, or handle this differently.

    # Let me reconsider: after processing pairs with addpd, %xmm0 low = sum of even-indexed squares,
    # %xmm0 high = sum of odd-indexed squares. At the end, we need to add them together.

    # So the tail with one element: we add it to either the low or high half.
    # Let's add to low half, then at the end combine.

    movsd  %xmm1, (%rsi)
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0

    .L_done:
    # Now %xmm0 has low half = sum of one set of squares, high half = sum of other set
    # We need to add them together
    # Use movhlps to get high half into another register, or use shufpd

    # Combine: we want to add low and high halves
    # movhlps extracts high half to low of another reg
    movhlps %xmm0, %xmm1
    # Now %xmm1 low = %xmm0 high, %xmm0 low = %xmm0 low
    # Wait, movhlps %xmm0, %xmm1 copies high half of %xmm0 to low half of %xmm1
    addpd  %xmm0, %xmm1     # This adds both halves: %xmm1 low + %xmm0 low, %xmm1 high + %xmm0 high
    # But we only need one of them. Let's just take the low half.
    # Actually, after addpd, both halves should be equal if we want the total.
    # No: %xmm1 = (high0 + low0, high0 + low0) if we think of it correctly?
    # Let me trace:
    #   %xmm0 = (L, H) where L = sum of low-set squares, H = sum of high-set squares
    #   movhlps %xmm0, %xmm1 => %xmm1 = (H, H)  [high half copied to both? No, only low]
    #   Actually movhlps moves high half of source to low half of dest. High half of dest is undefined.
    #   So %xmm1 = (H, undefined)
    #   addpd %xmm0, %xmm1 => %xmm1 = (L+H, undefined+H)
    #   We want L+H, which is in low half of %xmm1.

    # Extract low double and compute sqrt
    # Use movsd or just take low double for sqrt
    # sqrtsd operates on low double of the XMM register

    # First, let's make sure we have the right value in low half
    # Move low double to a clean state, or just use sqrtsd on %xmm1
    # But we need the result in %xmm0 for return

    # Let's move the low double of %xmm1 to %xmm0
    # Actually, we can just do sqrtsd on %xmm1 then move to %xmm0
    # Or: combine differently

    # Simpler: after getting total in low half of %xmm1, use sqrtsd
    sqrtsd %xmm1, %xmm1
    # Now %xmm1 low has sqrt(total)
    # Move to %xmm0
    # Use movhpd/movlpd or just mov the low double
    # Actually, we can use:
    movapd %xmm1, %xmm0    # Copy all of %xmm1 to %xmm0

    .L_ret_zero:
    ret

    .size nrm2, .-nrm2
