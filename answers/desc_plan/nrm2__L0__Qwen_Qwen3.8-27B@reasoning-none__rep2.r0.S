    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # rdi = n, rsi = x
    # xmm0 = accumulator, xmm1 = temporary

    xorpd  xmm0, xmm0        # Initialize accumulator to 0.0
    mov    rcx, rdi           # rcx = n (loop counter)

    # Main vectorized loop (SSE2, 2 doubles per iteration)
    # Process while rcx >= 2
    .Lloop:
    cmp    rcx, 2
    jl     .Lscalar           # If rcx < 2, go to scalar epilogue

    movupd xmm1, [rsi]        # Load x[2k], x[2k+1]
    mulpd  xmm1, xmm1, xmm1   # Square them
    addpd  xmm0, xmm1         # Add to accumulator

    add    rsi, 16            # Advance pointer by 16 bytes (2 * 8)
    sub    rcx, 2             # Decrement counter by 2
    jmp    .Lloop

.Lscalar:
    # Handle remaining 1 element (if rcx == 1)
    test   rcx, rcx
    je     .Lfinalize         # If rcx == 0, skip to finalize

    movsd  xmm1, [rsi]        # Load x[n-1]
    mulsd  xmm1, xmm1, xmm1   # Square it
    addsd  xmm0, xmm1         # Add to lower half of accumulator

.Lfinalize:
    # Sum the two halves of xmm0
    # xmm0 contains [sum_lo, sum_hi]
    # We need sum_lo + sum_hi
    movhlps xmm1, xmm0, xmm0  # Move high 64 bits of xmm0 to low 64 bits of xmm1
    addsd   xmm0, xmm1        # Add to low 64 bits of xmm0. Now xmm0[0] = total sum

    # Compute square root
    sqrtsd xmm0, xmm0         # sqrt(total sum)

    ret
    .size nrm2, .-nrm2
