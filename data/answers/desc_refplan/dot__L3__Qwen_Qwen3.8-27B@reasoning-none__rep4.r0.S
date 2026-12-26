    .text
    .globl dot
    .type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    # Return in xmm0

    movq    %rdi, %rbx          # rbx = n
    movq    %rsi, %r8           # r8 = x pointer
    movq    %rdx, %r9           # r9 = y pointer

    # Compute aligned count: r10 = n & ~3
    movq    %rbx, %r10
    andq    $-4, %r10

    # Clear 256-bit accumulator
    vpxor   %ymm0, %ymm0, %ymm0

    # Vector loop: process 4 doubles at a time
    # While r10 > 0, process 4 elements
    testq   %r10, %r10
    jz      .Lvec_done

.Lvec_loop:
    # Load 4 doubles from x (r8)
    vmovupd %ymmword_ptr (%r8), %ymm1
    # Load 4 doubles from y (r9)
    vmovupd %ymmword_ptr (%r9), %ymm2

    # Multiply element-wise
    vmulpd  %ymm1, %ymm2, %ymm1

    # Accumulate
    vaddpd  %ymm1, %ymm0, %ymm0

    # Advance pointers by 32 bytes (4 doubles)
    addq    $32, %r8
    addq    $32, %r9

    # Decrement remaining count
    subq    $4, %r10

    testq   %r10, %r10
    jg      .Lvec_loop

.Lvec_done:
    # Reduce the 4-lane ymm0 accumulator to a scalar in xmm0
    # Add upper 128 bits to lower 128 bits
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0

    # Now xmm0 has 2 doubles: sum of lane0+lane2 and lane1+lane3
    # Wait, no. ymm0 has 4 lanes. After vextractf128 $1, we get upper 128 bits.
    # vaddpd adds element-wise, so lower 128 bits of result = lane0+lane2, lane1+lane3
    # Now we need to add the two doubles in xmm0

    # Unpack low double to high double and add
    # Or use: shuffle then add
    vshufpd $0x1, %xmm0, %xmm0, %xmm1   # xmm1 = {lane1, lane0, lane1, lane0}... 
    # Actually simpler: add the two doubles
    # Use vaddsd after moving
    # Or: vinsertf128 to get both, then...
    
    # Simplest: add the two doubles in xmm0
    # Move low double to high, then add
    movhlps %xmm0, %xmm1          # xmm1 = {hi, hi, lo, lo} -> actually movhlps copies hi half to lo half
    vaddpd  %xmm0, %xmm1, %xmm0   # This gives {hi+lo, hi+lo, hi+lo, hi+lo}
    # The low double of xmm0 is now the sum

    # Scalar loop for remaining elements
    # r10 = n & ~3, so remaining = n - r10
    movq    %rbx, %r11
    subq    %r10, %r11            # r11 = number of remaining scalar elements
    testq   %r11, %r11
    jz      .Lscalar_done

.Lscalar_loop:
    # Load x and y as scalars
    vmovsd  (%r8), %xmm1
    vmovsd  (%r9), %xmm2
    vmulpd  %xmm1, %xmm2, %xmm1   # Multiply
    vaddsd  %xmm1, %xmm0, %xmm0   # Add to accumulator (low double)

    addq    $8, %r8
    addq    $8, %r9
    subq    $1, %r11
    testq   %r11, %r11
    jg      .Lscalar_loop

.Lscalar_done:
    vzeroupper
    ret
