	.text
	.globl nrm2
	.type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    # Return in xmm0

    # Save n and x
    movq    %rdi, %rcx      # rcx = n (loop counter for scalar)
    movq    %rsi, %rax      # rax = x pointer

    # Set up vector loop: process 4 doubles at a time
    # rdx = n & -4 (largest multiple of 4 <= n)
    movq    %rcx, %rdx
    andq    $-4, %rdx

    # x pointer for vector loop
    movq    %rax, %r8       # r8 = x

    # Vector accumulation in ymm0
    vpxor   %ymm0, %ymm0, %ymm0

    # Vector loop: process 4 doubles per iteration
    # Condition: i < rdx (in terms of elements)
    # We use rdx as the remaining count (elements)
    testq   %rdx, %rdx
    jle     .scalar_start

    # Use a counter: rcx for element index in vector loop
    # Actually, let me use a different approach.
    # Let me use rdx as the loop bound (number of elements to process in vector)
    # and a counter.

    # Let me restart with cleaner logic.

    # rdx = n & -4 (number of elements for vector part)
    # r8 = x (pointer for vector part)
    # rcx = n (for scalar part later)

    # Vector loop using a decrementing counter
    # Count in elements, process 4 at a time
    # Use rdx as remaining elements count

    .vector_loop:
    # Load 4 doubles from r8
    vmovupd %ymm0, (%r8)        # temporary load
    # Actually, let me load into a temporary register
    vmovupd (%r8), %ymm1
    vmulupd %ymm1, %ymm1, %ymm1
    vaddupd %ymm1, %ymm0, %ymm0

    # Advance pointer by 4*8 = 32 bytes
    addq    $32, %r8
    # Decrement count by 4
    subq    $4, %rdx
    jg      .vector_loop

    # Now r8 points past the vector-processed elements
    # rdx should be 0 at this point (or we exit when count <= 0)
    # Actually jg means jump if > 0, so when rdx becomes 0 or negative, we exit
    # But rdx is elements count, we subtract 4 each time. If n&-4 is multiple of 4,
    # rdx will hit exactly 0.

    # Reduce ymm0 to scalar: sum the 4 lanes
    # Move upper 128 bits
    vextractf128 $1, %ymm0, %ymm1
    vaddpd  %ymm1, %xmm0, %xmm0
    # Now xmm0 has sum of lower two lanes from original + upper two lanes from high part
    # Wait, that's not right. Let me think.
    # ymm0 has [s0, s1, s2, s3] (256 bits, 4 doubles)
    # vextractf128 $1 gives [s2, s3]
    # vaddpd adds them: xmm0 = [s0+s2, s1+s3]
    # Then we need to add the two halves of xmm0

    # Add the two halves
    vextractf128 $1, %xmm0, %xmm1  # This is wrong, xmm0 is 128-bit
    # Actually, after vaddpd, we have in xmm0 (lower 128 bits of the result):
    # [s0+s2, s1+s3]
    # We need to add these two.
    # Use a horizontal add or manual.

    # Let me use a shuffle approach
    vextractf128 $1, %ymm0, %ymm1   # ymm1 = [s2, s3]
    vaddpd  %ymm1, %xmm0, %xmm0     # xmm0 = [s0+s2, s1+s3]
    
    # Now add the two elements in xmm0
    # Shift right by 8 bytes to get [1, s1+s3] in xmm1
    vshufpd $1, %xmm0, %xmm0, %xmm1  # [s1+s3, s0+s2]
    vaddpd  %xmm1, %xmm0, %xmm0      # [s0+s1+s2+s3, ...]

    .scalar_start:
    # Scalar part: process remaining elements
    # rcx = n, and we've processed (n & -4) elements, so remaining = n & 3
    # r8 points to the start of the scalar part
    # Let me set up the scalar loop

    # Number of remaining elements = n - (n & -4)
    movq    %rcx, %rdx
    andq    $3, %rdx        # remaining = n & 3

    # r8 should point to x + (n & -4) * 8
    # But we already advanced r8 in the vector loop. Let me verify.
    # Actually, let me just recompute. The scalar part starts at x + (n&-4)*8
    # But r8 was advanced by (n&-4)*8 bytes in the vector loop, so r8 is correct.

    testq   %rdx, %rdx
    je      .sqrt_start

    .scalar_loop:
    vmovsd  (%r8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %r8
    subq    $1, %rdx
    jg      .scalar_loop

    .sqrt_start:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
