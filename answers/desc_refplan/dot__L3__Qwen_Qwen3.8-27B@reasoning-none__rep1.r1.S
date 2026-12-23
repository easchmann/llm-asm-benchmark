    .globl dot
    .type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    movq    %rdi, %rax
    andq    $-4, %rax              # rax = n & ~3 (number of elements to process in vector part)

    vpxor   %ymm0, %ymm0, %ymm0    # ymm0 = 0.0 (accumulator for 4 lanes)

    # Pointers for vector loop: we'll use rsi and rdx as running pointers
    # Start at x[0], y[0]
    # We'll iterate rax/4 times, loading 4 doubles each time

    movq    %rax, %rcx             # rcx = number of elements left to process in vector loop (multiple of 4)

.Lvec_loop:
    testq   %rcx, %rcx
    je      .Lvec_done

    # Load 4 doubles from x (rsi) and y (rdx)
    vmovupd (%rsi), %ymm1          # ymm1 = x[0..3]
    vmovupd (%rdx), %ymm2          # ymm2 = y[0..3]

    # Multiply element-wise
    vmulpd  %ymm1, %ymm2, %ymm1    # ymm1 = x * y

    # Add to accumulator
    vaddpd  %ymm1, %ymm0, %ymm0    # ymm0 += x*y

    # Advance pointers by 32 bytes (4 doubles)
    addq    $32, %rsi
    addq    $32, %rdx

    # Decrement counter
    subq    $4, %rcx
    jmp     .Lvec_loop

.Lvec_done:
    # Reduce ymm0 to scalar in xmm0
    # ymm0 = [d, c, b, a] in little-endian (lane 0 = low 128 bits = [d, c], lane 1 = [b, a])
    # Actually in memory: ymm0 holds 4 doubles. Lane 0 (xmm0) has elements 0 and 1.
    # We want to sum all 4.

    # Extract upper 128 bits into ymm1
    vextractf128 $1, %ymm0, %ymm1  # ymm1 = upper 128 bits of ymm0

    # Add upper 128 bits to lower 128 bits (using xmm form)
    # We need to add the 128-bit vectors. Let's use the xmm registers.
    # Convert: we want to add (xmm part of ymm1) to (xmm part of ymm0)
    # But vaddpd with xmm operands: we can do this by using the 128-bit versions.

    # Let's do it differently: 
    # xmm0 (lower part of ymm0) + xmm1 (lower part of ymm1) 
    # But we need to extract as xmm. 

    # Alternative approach:
    # Add the two 128-bit halves
    vaddpd    %ymm1, %ymm0, %ymm0  # This adds 256-bit, not what we want for reduction

    # Let me reconsider. Standard reduction:
    # 1. Extract upper 128 bits to xmm1 (we already have ymm1)
    # 2. Add lower 128 bits of ymm0 and lower 128 bits of ymm1 (i.e., xmm0 part and xmm1 part)
    #    This gives [a+c, b+d] in the lower 128 bits
    # 3. Shuffle to get [b+d, a+c] 
    # 4. Add to get [a+b+c+d, a+b+c+d]

    # Step 2: Add the 128-bit vectors
    # We'll use the xmm registers. The lower 128 bits of ymm0 is accessible as xmm0,
    # and lower 128 bits of ymm1 is accessible as xmm1.
    # But we've been using ymm0 and ymm1. Let's be explicit.

    # Actually, let's use a cleaner approach:
    # After vextractf128 $1, %ymm0, %ymm1, we have:
    # ymm0 = [elem3, elem2, elem1, elem0] (full 256-bit)
    # ymm1 = [elem3, elem2, elem1, elem0] (only lower 128 bits are the upper part of original)
    # Wait, vextractf128 $1 extracts the upper 128 bits into the destination 128-bit register.
    # So ymm1 will have the upper 128 bits in its lower 128 bits.

    # Let's restart the reduction more carefully:
    # ymm0 contains 4 doubles: let's call them [d, c, b, a] where a is lowest address.
    # Lower 128 bits of ymm0 = [d, c] (as xmm0)
    # Upper 128 bits of ymm0 = [b, a] (extracted to ymm1, which becomes xmm1)

    # Add lower 128 bits: [d, c] + [b, a] = [d+b, c+a]
    # Shuffle: swap to get [c+a, d+b]
    # Add: [d+b+c+a, c+a+d+b] = [total, total]

    # Let's implement:
    # We already did vextractf128 $1, %ymm0, %ymm1
    # Now add the 128-bit parts. We'll use the 128-bit form of vaddpd.
    # In AT&T, when using xmm registers with SSE instructions, it's 128-bit.

    vaddpd    %xmm1, %xmm0, %xmm0  # xmm0 = [d+b, c+a] (lower 128 bits of ymm0 + lower 128 bits of ymm1)

    # Now shuffle: swap the two doubles in xmm0
    vshufpd   $0x1, %xmm0, %xmm0, %xmm0  # xmm0 = [c+a, d+b]

    # Add the two lanes
    vaddpd    %xmm0, %xmm0, %xmm0  # xmm0 = [c+a+d+b, d+b+c+a] = [total, total]

    # Result is in xmm0, lane 0

    # Now handle scalar remainder
    # rsi has been advanced by (number of vector elements * 8)
    # rdi is original n
    # Number of scalar elements = n - (n & ~3) = n & 3
    # Let's compute how many elements we've processed: (original rax) elements
    # Actually, we used rcx which counted down from rax. So we processed rax elements.
    # Remaining = rdi - rax = rdi & 3

    movq    %rdi, %rcx
    andq    $3, %rcx               # rcx = number of scalar elements to process

    # rsi and rdx already point to the next unprocessed elements

.Lscalar:
    testq   %rcx, %rcx
    je      .Ldone

    vmovsd  (%rsi), %xmm1
    vmulsd  (%rdx), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jmp     .Lscalar

.Ldone:
    vzeroupper
    ret

    .size dot, .-dot
