    .text
    .globl dot
    .type dot, @function
dot:
    # Arguments:
    # rdi = n (long)
    # rsi = x (const double *)
    # rdx = y (const double *)
    # Return in xmm0

    # We'll use a simple loop that processes one element at a time
    # For a more optimized version, we could use SIMD to process multiple
    # elements at once, but let's first ensure correctness.

    # Let's use AVX2 to process 4 doubles at a time (256-bit = 4 * 8 bytes)

    # Save n in rax for convenience
    mov rax, rdi

    # Initialize sum to 0.0 in a YMM register
    vxorps ymm0, ymm0, ymm0

    # Check if n is less than 4
    cmp rax, 4
    jb .Ltail

    # Main loop: process 4 doubles at a time
    # We'll use the aligned load if possible, but since pointers might not be aligned,
    # we'll use unaligned loads to be safe.
.Lloop:
    # Load 4 doubles from x (256 bits)
    vmovupd ymm1, (rsi)
    # Load 4 doubles from y (256 bits)
    vmovupd ymm2, (rdx)
    # Multiply element-wise
    vmulpd ymm1, ymm1, ymm2
    # Add to accumulator
    vaddpd ymm0, ymm0, ymm1

    # Advance pointers by 32 bytes (4 doubles)
    add rsi, 32
    add rdx, 32
    sub rax, 4

    # Check if we have at least 4 more elements
    cmp rax, 4
    jnb .Lloop

    # Now we need to reduce ymm0 to a single double in xmm0
    # ymm0 contains [s0, s1, s2, s3] where each is a double
    # We need s0 + s1 + s2 + s3

    # Move the high 128 bits to a temporary
    vpermilpd ymm1, ymm0, 0x55  # swap within 128-bit halves: [s1, s0, s3, s2]
    # Actually, let's think about this more carefully.
    # ymm0: [d0, d1, d2, d3] where d0 is at offset 0, d3 at offset 24
    # We want to compute d0+d1+d2+d3

    # Let's use a different approach:
    # Extract high 128 bits
    vextracthi128 xmm1, ymm0, 1   # xmm1 = [d2, d3]
    vmovupd xmm2, ymm0             # xmm2 = [d0, d1]

    # Add them
    vaddpd xmm2, xmm2, xmm1        # xmm2 = [d0+d2, d1+d3]

    # Now we need to sum the two doubles in xmm2
    # Unpack to get the high element
    vshufpd xmm3, xmm2, xmm2, 0x1  # xmm3 = [d1+d3, d1+d3]
    # Or better: use vextractf128 isn't available for xmm. Let's use:
    # Move high 64 bits to a temp and add

    # Actually, let's just do:
    # xmm2 = [a, b] where a = d0+d2, b = d1+d3
    # We want a + b

    # Use vpermilpd or vshufpd
    vshufpd xmm3, xmm2, xmm2, 1   # swap: xmm3 = [b, b]
    vaddpd xmm2, xmm2, xmm3        # xmm2 = [a+b, a+b]

    # Now xmm2[0] (the low 64 bits) has our answer
    vmovsd xmm0, xmm2

    # Handle remaining elements (0 to 3)
    # rax has the remaining count (0-3)
    # But wait, we need to handle the tail properly.
    # Actually, after the main loop, rax could be 0, 1, 2, or 3.
    # But we also need to handle the case where n < 4 initially.

    # Let's restructure: after the main loop, if rax > 0, process remaining
    # But we've already consumed 4 * (n/4) elements. The remaining is rax.
    # However, we need to be careful: the tail should use the current positions of rsi, rdx.

    # Let's handle the tail with a scalar loop for remaining elements
    test rax, rax
    jz .Ldone

.Ltail_loop:
    vmulsd xmm1, (rsi), (rdx)
    vaddsd xmm0, xmm0, xmm1
    add rsi, 8
    add rdx, 8
    dec rax
    jnz .Ltail_loop

.Ldone:
    ret

    # If n < 4, we go here
.Ltail:
    # Initialize and do scalar loop
    # rax already has n (which is < 4)
    test rax, rax
    jz .Ldone2

.Ltail_loop2:
    vmulsd xmm1, (rsi), (rdx)
    vaddsd xmm0, xmm0, xmm1
    add rsi, 8
    add rdx, 8
    dec rax
    jnz .Ltail_loop2

.Ldone2:
    ret
