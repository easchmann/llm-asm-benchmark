    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # rdi = n, rsi = x
    # xmm0 = accumulator, xmm1 = temporary

    xorpd  xmm0, xmm0        # Initialize accumulator to 0.0
    mov    %rdi, %rcx        # rcx = n (loop counter)

    # Main vectorized loop (SSE2, 2 doubles per iteration)
    # Process while rcx >= 2
    .Lloop:
    cmp    $2, %rcx
    jl     .Lscalar           # If rcx < 2, go to scalar epilogue

    movupd (%rsi), %xmm1     # Load x[2k], x[2k+1]
    mulpd  %xmm1, %xmm1      # Square them
    addpd  %xmm1, %xmm0      # Add to accumulator

    add    $16, %rsi          # Advance pointer by 16 bytes (2 * 8)
    sub    $2, %rcx           # Decrement counter by 2
    jmp    .Lloop

.Lscalar:
    # Handle remaining 1 element (if rcx == 1)
    test   %rcx, %rcx
    je     .Lfinalize         # If rcx == 0, skip to finalize

    movsd  (%rsi), %xmm1     # Load x[n-1]
    mulsd  %xmm1, %xmm1      # Square it
    addsd  %xmm1, %xmm0      # Add to lower half of accumulator

.Lfinalize:
    # Sum the two halves of xmm0
    # xmm0 contains [sum_lo, sum_hi]
    # We need sum_lo + sum_hi
    movhlps %xmm0, %xmm1     # Move high 64 bits of xmm0 to low 64 bits of xmm1
    addsd   %xmm1, %xmm0     # Add to low 64 bits of xmm0. Now xmm0[0] = total sum

    # Compute square root
    sqrtsd %xmm0, %xmm0      # sqrt(total sum)

    ret
    .size nrm2, .-nrm2
