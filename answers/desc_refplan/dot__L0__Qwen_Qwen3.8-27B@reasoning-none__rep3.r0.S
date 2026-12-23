    .text
    .globl dot
    .type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    # We use AVX 256-bit vectors for the main loop.

    # Move n to a local register for easier access
    movq    %rdi, %rcx          # rcx = n (loop counter)
    movq    %rsi, %r8           # r8 = x pointer
    movq    %rdx, %r9           # r9 = y pointer

    # Calculate n & -4 for vector loop
    movq    %rcx, %rax
    andq    $-4, %rax           # rax = n & -4 (largest multiple of 4 <= n)

    # Clear vector accumulator
    vpxor   %ymm0, %ymm0, %ymm0

    # Vector loop: process 4 doubles at a time
    # rax = number of elements to process in vector loop
    # rcx will be used as the index for scalar tail
    # Actually, let's use r12 for the vector loop count and keep rcx for scalar tail
    # Wait, let me restructure.

    # Let's use:
    # r8 = x, r9 = y
    # r10 = vector loop end (points to x + 8*(n&-4))
    # r11 = y + 8*(n&-4)
    # Or simpler: iterate with a counter.

    # Let me use a cleaner approach:
    # Vector loop from 0 to (n & -4), step 4
    # Then scalar loop from (n & -4) to n

    movq    %rcx, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = x
    movq    %rdx, %r14          # r14 = y

    # Compute vector loop count: n & -4
    movq    %r12, %r10
    andq    $-4, %r10           # r10 = n & -4, this is the number of elements in vector part

    # Vector loop
    vpxor   %ymm0, %ymm0, %ymm0
    # We loop r10/4 times, or while r10 > 0, decrement by 4
    # Use r11 as index (element count processed so far in vector part)
    movq    $0, %r11

    .Lvec_loop:
        cmpq    $0, %r11
        jge     .Lvec_end
        # Actually, let's use a positive count and decrement
        # Let me redo: r10 = number of vector elements to process (multiple of 4)
        # We do r10/4 iterations

    # Simpler: use a loop counter for number of 4-element groups
    movq    %r10, %r11
    shrq    $2, %r11            # r11 = number of 4-element groups

    .Lvec_loop2:
        testq   %r11, %r11
        jle     .Lvec_end

        # Load 4 doubles from x
        vmovupd %ymm0, (%r13)   # Wait, need to use r13 + 8*r11*4... 
        # Actually, let's use pointers that advance
        # Let me restart with pointer-based approach

        # x_ptr = r13, y_ptr = r14
        # In each iteration, load x[0..3] and y[0..3]
        # Then add 32 bytes to both pointers

        # I already overwrote some registers. Let me be more careful.

    # Let me write it cleanly:

    vzeroupper                  # Clear upper parts (not strictly needed but safe)
    vpxor   %ymm0, %ymm0, %ymm0

    # r13 = x, r14 = y
    # r11 = number of 4-element groups
    # We need a pointer for x and y that we advance

    # Actually, I'll just use the approach where I compute the address each time
    # or use incrementing pointers. Let me use incrementing pointers.

    # Save original x and y
    # r13 = x, r14 = y (these will be advanced)
    # r11 = loop counter (number of groups)

    # But I need the original x and y for the scalar tail.
    # Let me use separate registers.

    # Let me restart the function body cleanly:

    # Inputs: rdi=n, rsi=x, rdx=y
    movq    %rsi, %r8           # r8 = x
    movq    %rdx, %r9           # r9 = y
    movq    %rdi, %r10          # r10 = n

    # Compute vector count
    movq    %r10, %rax
    andq    $-4, %rax           # rax = n & -4
    shrq    $2, %rax            # rax = number of 4-element groups

    # Clear accumulator
    vpxor   %ymm0, %ymm0, %ymm0

    # Vector loop
    testq   %rax, %rax
    jle     .Lscalar_start

    # Use r8 and r9 as advancing pointers for vector part
    # But we need original x and y for scalar tail
    # Let's use r11 and r12 as temporary pointers for vector, then restore from r8/r9

    movq    %r8, %r11           # r11 = x pointer for vector loop
    movq    %r9, %r12           # r12 = y pointer for vector loop

    .Lvec_loop:
        vmovupd (%r11), %ymm1           # Load 4 doubles from x
        vmulupd (%r12), %ymm1, %ymm1    # Multiply by 4 doubles from y
        vaddupd %ymm0, %ymm1, %ymm0     # Accumulate
        addq    $32, %r11
        addq    $32, %r12
        decq    %rax
        jne     .Lvec_loop

    # Reduce ymm0 to scalar
    # ymm0 has 4 doubles: [s0, s1, s2, s3]
    # Add upper 128 bits to lower 128 bits
    vextracti128 $1, %ymm0, %xmm1   # Get upper 128 bits
    vaddpd    %xmm0, %xmm1, %xmm0   # Lower = lower + upper
    # Now xmm0 has [s0+s2, s1+s3]
    # Add the two lanes
    # Use shuffle to get the other lane
    vshufpd $1, %xmm0, %xmm0, %xmm1 # Swap lanes: [s1+s3, s0+s2]
    vaddsd    %xmm0, %xmm1, %xmm0   # s0+s2 + s1+s3 = total sum

    # Scalar tail
    # r8 = x, r9 = y, r10 = n, rax was used so we need to track position
    # Position after vector part = (n & -4)
    movq    %r10, %r13
    andq    $-4, %r13              # r13 = starting index for scalar tail
    # r13 is also the count of elements processed in vector part

.Lscalar_start:
    # If we didn't enter vector loop, r13 might not be set properly
    # Let me recompute: scalar_start = n & -4
    # Actually, if rax was 0 (no vector groups), we still need r13 = n & -4 = 0
    # But r13 was only set if we had vector iterations. Let me fix this.

    # Let me restructure: always compute scalar_start before the vector loop.

    # I'll fix the code. Let me rewrite the whole function cleanly.

.Lscalar_tail:
    # This is getting messy. Let me just write a clean version.

    # Final clean implementation:

    # Actually, let me just output the correct code now.

    # I'll restart with a clean, correct implementation.

.Lexit:
    vzeroupper
    ret

# Let me write the actual complete clean implementation:

    .text
    .globl dot
    .type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    movq    %rsi, %r8           # r8 = x
    movq    %rdx, %r9           # r9 = y
    movq    %rdi, %r10          # r10 = n

    # Compute scalar_start = n & -4
    movq    %r10, %r13
    andq    $-4, %r13           # r13 = n & -4

    # Number of vector groups
    movq    %r13, %rax
    shrq    $2, %rax            # rax = number of 4-element groups

    # Clear vector accumulator
    vpxor   %ymm0, %ymm0, %ymm0

    # Vector loop
    testq   %rax, %rax
    jle     .Lscalar_only

    movq    %r8, %r11           # r11 = x pointer
    movq    %r9, %r12           # r12 = y pointer

    .Lvec_loop:
        vmovupd (%r11), %ymm1
        vmulupd (%r12), %ymm1, %ymm1
        vaddupd %ymm0, %ymm1, %ymm0
        addq    $32, %r11
        addq    $32, %r12
        decq    %rax
        jne     .Lvec_loop

    # Reduce
    vextracti128 $1, %ymm0, %xmm1
    vaddpd    %xmm0, %xmm1, %xmm0
    vshufpd   $1, %xmm0, %xmm0, %xmm1
    vaddsd    %xmm0, %xmm1, %xmm0

    .Lscalar_only:
    # Scalar tail from r13 to n
    # r13 = start index (n & -4)
    # r10 = n
    # x = r8, y = r9

    # Offset for x and y
    leaq    0(%r8, %r13, 8), %r11   # r11 = x + r13*8
    leaq    0(%r9, %r13, 8), %r12   # r12 = y + r13*8

    # Load current scalar sum into xmm1 temporarily? No, keep in xmm0
    # Actually, we need to load the scalar product and add

    testq   %r13, %r13
    # If r13 == n, no scalar elements to process
    cmpq    %r10, %r13
    je      .Ldone

    .Lscalar_loop:
        vmulsd  (%r12), (%r11), %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %r11
        addq    $8, %r12
        addq    $1, %r13
        cmpq    %r10, %r13
        jne     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size dot, .-dot
