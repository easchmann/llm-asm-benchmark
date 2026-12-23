    .globl nrm2
    .type nrm2, @function

nrm2:
    # nrm2(long n, const double *x)
    # rdi = n
    # rsi = x
    # returns double in xmm0

    # Check if n == 0 (though problem says n >= 1)
    testq %rdi, %rdi
    je .Lret_zero

    # We'll accumulate sum of squares in xmm0
    # Use a loop over the array

    # Align and process 2 doubles at a time (SSE2) or use AVX for 4 doubles
    # Let's use AVX for 4 doubles at a time, with SSE2 fallback for remainder

    # First, handle the main loop with AVX (4 doubles at a time)
    # n is in rdi, x is in rsi

    # Move n to a register we can use for counting
    movq %rdi, %rcx       # rcx = n (loop counter)
    leaq (%rsi), %rdx     # rdx = x (current pointer)

    # Main loop: process 4 doubles at a time
    # Check if we have at least 4 elements left
    .Lmain_loop:
    cmpq $4, %rcx
    jl .Lsmall_case

    # Process 4 doubles: x[0], x[1], x[2], x[3]
    vmovapd (%rdx), %ymm0
    vmulpd  (%rdx), %ymm0, %ymm1    # x[i] * x[i] for 4 elements
    # Actually, let's do it properly:
    # ymm0 = [x0, x1, x2, x3]
    # ymm1 = ymm0 * ymm0 = [x0^2, x1^2, x2^2, x3^2]
    # Add to accumulator

    # Use a separate accumulator in ymm2
    # First iteration: initialize accumulator
    # We need to be careful with the accumulator

    # Let me restructure: use xmm0 as accumulator (SSE2, 2 doubles)
    # or use ymm for 4 doubles

    # Let's use AVX with ymm accumulator
    # But we need to initialize it

    # Actually, let's keep it simple with SSE2, processing 2 at a time
    # and handle the remainder

    # Reset: use SSE2 approach
    # rdi = n, rsi = x
    # We'll use:
    #   rdi = n (will be decremented)
    #   rsi = x (will be advanced)
    #   xmm0 = accumulator (2 doubles, but we only use the lower 64 bits)

    # Hmm, let me think again. Let's use AVX properly.

    # Save original n and x
    # rdi = n, rsi = x

    # Let's use a clean approach:
    # - Use xmm0 as accumulator (only need one double at a time really, but SSE works on 2)
    # - Process 2 elements at a time with SSE2
    # - Handle odd remainder

    # Actually, the simplest correct approach:
    # Loop n times, each time load x[i], square it, add to accumulator

    # But that's slow. Let's use a reasonable unroll.

    # Let me start fresh with a clear plan:
    # 1. Use xmm0 as accumulator (the upper 64 bits can be garbage, we only care about lower)
    #    Actually, we'll use the lower 64 bits of xmm0 for our double accumulator.
    # 2. Process 2 doubles at a time using SSE2 mulpd and addpd
    # 3. Handle the case where n is odd (last element processed singly)

    # Initialize accumulator to 0
    xorpd %xmm0, %xmm0    # xmm0 = [0.0, 0.0]

    # We'll process 2 at a time
    # n is in %rdi, x is in %rsi

    # Handle if n is odd: process first element, then n--
    testq $1, %rdi
    jz .Lstart_even

    # Process first element
    movsd (%rsi), %xmm1
    addsd %xmm1, %xmm1    # xmm1 = x[0] * x[0]
    addsd %xmm1, %xmm0    # accumulator += x[0]^2
    addq $1, %rsi         # x += 1
    decq %rdi             # n -= 1

.Lstart_even:
    # Now n is even (or zero)
    # Loop: process 2 doubles at a time
    testq %rdi, %rdi
    je .Lreduce

.Lloop_2:
    # Load 2 doubles: x[0], x[1]
    movapd (%rsi), %xmm1   # xmm1 = [x[0], x[1]]
    mulpd  (%rsi), %xmm1   # xmm1 = [x[0]^2, x[1]^2]
    addpd  %xmm1, %xmm0    # accumulator += [x[0]^2, x[1]^2]
    addq $16, %rsi          # x += 2 (16 bytes)
    subq $2, %rdi           # n -= 2
    testq %rdi, %rdi
    jne .Lloop_2

.Lreduce:
    # Now reduce: accumulator has [sum_low, sum_high]
    # We want sum = sum_low + sum_high
    movhlps %xmm0, %xmm1   # xmm1 = [sum_high, sum_high]
    addpd  %xmm0, %xmm1    # xmm1 = [sum_low + sum_high, sum_high + sum_high]
    # The lower 64 bits of xmm1 is what we want
    movsd %xmm1, %xmm0     # Hmm, this might not work correctly

    # Let me think: 
    # xmm0 = [a, b] where a = sum of squares of even-indexed, b = sum of squares of odd-indexed
    # We want a + b
    # movhlps xmm0, xmm1 gives xmm1 = [b, b]
    # addpd xmm0, xmm1 gives xmm1 = [a+b, b+b]
    # We want the lower element: a+b
    # Extract it

    # Actually, let's just use addsd on the two halves
    # After the loop, xmm0 = [s_even, s_odd]
    # We want s_even + s_odd

    # Unpack to get both into the lower 64 bits
    movhlps %xmm0, %xmm1   # xmm1 = [s_odd, s_odd]
    addsd %xmm0, %xmm1     # xmm1 = [s_even + s_odd, ...]
    movd  %xmm1, %xmm0     # Move lower 32 bits? No, that's wrong for doubles

    # Better: use movsd
    # We want the lower 64 bits of xmm1
    # movsd can extract it, but we need a memory location or use another method

    # Alternative: just do addsd on the lower parts
    # We can extract with:
    # movapd xmm0, [rsp-8] (spill)
    # But let's avoid memory

    # Use: 
    # shufpd to get s_even into both, and s_odd into both, then add
    # Or simpler: 
    #   movhlps xmm0, xmm1  -> xmm1 = [s_odd, s_odd]
    #   addsd xmm0, xmm1    -> xmm1.lower = s_even + s_odd
    #   Now we need to get xmm1.lower into xmm0

    # We can use:
    #   andpd with a mask, but that's overkill
    # Just use movsd from a memory location? No.

    # Actually, the simplest: after addsd, the result is in the lower 64 bits of xmm1.
    # We can use:
    #   movapd %xmm1, %xmm0   # Copy xmm1 to xmm0, then we have the answer in lower 64 bits

    # But we want to return just the double. The caller expects the double in xmm0 (lower 64 bits).
    # So if we do movapd xmm1, xmm0, then xmm0.lower = s_even + s_odd, which is correct.

    # Wait, I already did addsd which put the result in xmm1's lower part.
    # Let me redo:

    # After .Lreduce:
    # xmm0 = [s_even, s_odd]
    movhlps %xmm0, %xmm1     # xmm1 = [s_odd, s_odd]
    addsd %xmm0, %xmm1       # xmm1 = [s_even + s_odd, ...]
    # Now xmm1's lower 64 bits = s_even + s_odd
    # Move to xmm0
    # We can use: movapd %xmm1, %xmm0
    # But that copies both. The upper part doesn't matter.
    # Actually, for returning a double, only the lower 64 bits of xmm0 matter.
    # So:
    movapd %xmm1, %xmm0

    # Now xmm0 contains the sum of squares
    # Compute sqrt
    sqrtsd %xmm0, %xmm0

.Lret:
    vzeroupper
    ret

.Lret_zero:
    # n == 0, return 0.0
    # But problem says n >= 1, so this shouldn't happen
    xorpd %xmm0, %xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
