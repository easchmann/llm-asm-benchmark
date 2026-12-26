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

    # Loop: process 2 elements at a time while we have at least 2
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

    .L_done:
    # Now %xmm0 has low half = sum of one set of squares, high half = sum of other set
    # We need to add them together
    # Use movhlps to get high half into another register

    # Combine: we want to add low and high halves
    movhlps %xmm0, %xmm1
    # Now %xmm1 low = %xmm0 high
    # %xmm0 low = %xmm0 low
    addpd  %xmm0, %xmm1     # %xmm1 low = low0 + high0, %xmm1 high = (undefined + high0)
    # We want low0 + high0, which is in low half of %xmm1

    # Extract low double and compute sqrt
    # sqrtsd operates on low double of the XMM register
    sqrtsd %xmm1, %xmm1
    # Now %xmm1 low has sqrt(total)
    # Move to %xmm0 for return
    movapd %xmm1, %xmm0

    .L_ret_zero:
    ret

    .size nrm2, .-nrm2
