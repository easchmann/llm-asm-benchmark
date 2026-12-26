    .section .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # nrm2(long n, const double *x)
    # %rdi = n
    # %rsi = x
    # Returns double in %xmm0

    # Handle edge case: if n == 0, return 0.0
    # But problem says n >= 1, so we can skip or handle for safety.
    # Let's handle n <= 0 just in case.
    testq   %rdi, %rdi
    jle     .Lreturn_zero

    # Initialize accumulators to 0.0
    # We'll use 4 independent accumulators to allow better ILP
    pxor    %xmm0, %xmm0
    pxor    %xmm1, %xmm1
    pxor    %xmm2, %xmm2
    pxor    %xmm3, %xmm3

    # Save n and x pointer
    movq    %rdi, %rcx    # %rcx = n
    # %rsi = x pointer

    # Compute how many 16-byte aligned blocks we can process
    # Each iteration processes 4 doubles (32 bytes)
    # We need at least 4 elements for the main loop

    # Check if n >= 4
    cmpq    $4, %rcx
    jl      .Ltail

    # Main loop: process 4 doubles at a time
.Lmain_loop:
    # Load 4 doubles
    movapd  (%rsi), %xmm4
    movapd  16(%rsi), %xmm5

    # Multiply with themselves
    mulpd   %xmm4, %xmm4
    mulpd   %xmm5, %xmm5

    # Add to accumulators
    # We can use different accumulators to reduce dependency chain
    addpd   %xmm4, %xmm0
    addpd   %xmm5, %xmm1

    # Advance pointer and counter
    addq    $32, %rsi
    subq    $4, %rcx

    cmpq    $4, %rcx
    jge     .Lmain_loop

    # Tail: process remaining 0 to 3 elements
.Ltail:
    # %rcx has remaining count (0 to 3)
    # Process one at a time for simplicity in tail
    # But we can do a small unroll

    # If remaining is 0, skip
    testq   %rcx, %rcx
    je      .Lreduce

    # Process elements one by one in tail
    # Load first remaining element
    movsd   (%rsi), %xmm4
    mulpd   %xmm4, %xmm4
    addpd   %xmm4, %xmm2
    addq    $8, %rsi
    decq    %rcx

    testq   %rcx, %rcx
    je      .Lreduce

    # Second element
    movsd   (%rsi), %xmm4
    mulpd   %xmm4, %xmm4
    addpd   %xmm4, %xmm2
    addq    $8, %rsi
    decq    %rcx

    testq   %rcx, %rcx
    je      .Lreduce

    # Third element
    movsd   (%rsi), %xmm4
    mulpd   %xmm4, %xmm4
    addpd   %xmm4, %xmm2
    addq    $8, %rsi
    decq    %rcx

    # (No fourth in tail since main loop takes care of groups of 4)

.Lreduce:
    # Now we have 4 accumulators: %xmm0, %xmm1, %xmm2, %xmm3
    # Each contains two partial sums (lo and hi)
    # First, sum each pair: lo + hi
    # Then combine all four

    # For each accumulator, add lo + hi
    # Do this for all 4
    # %xmm0: [s0_lo, s0_hi]
    # %xmm1: [s1_lo, s1_hi]
    # %xmm2: [s2_lo, s2_hi]
    # %xmm3: [s3_lo, s3_hi]

    # Step 1: For each, shuffle and add
    # Let's first combine %xmm0 and %xmm1, and %xmm2 and %xmm3

    # Combine %xmm0 and %xmm1
    addpd   %xmm0, %xmm1      # %xmm1 = [s0_lo+s1_lo, s0_hi+s1_hi]

    # Combine %xmm2 and %xmm3
    addpd   %xmm2, %xmm3      # %xmm3 = [s2_lo+s3_lo, s2_hi+s3_hi]

    # Now combine %xmm1 and %xmm3
    addpd   %xmm1, %xmm3      # %xmm3 = [total_lo, total_hi]

    # Now %xmm3 has [total_lo, total_hi]
    # Add them: total_lo + total_hi
    # Use movhlps to get high into another register, then add
    movhlps %xmm3, %xmm0
    addsd   %xmm0, %xmm3      # %xmm3 = total_lo + total_hi

    # Compute square root
    sqrtsd  %xmm3, %xmm0      # Return in %xmm0

    ret

.Lreturn_zero:
    # Return 0.0
    pxor    %xmm0, %xmm0
    ret

    .size nrm2, .-nrm2
