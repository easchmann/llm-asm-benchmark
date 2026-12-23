    .text
    .globl dot
    .type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    # Return in xmm0
    # Only use caller-saved registers

    movq    %rdi, %r10          # r10 = n
    movq    %rsi, %r8           # r8 = x pointer
    movq    %rdx, %r9           # r9 = y pointer

    # Compute aligned count: r11 = n & ~3
    movq    %r10, %r11
    andq    $-4, %r11

    # Clear 256-bit accumulator
    vpxor   %ymm0, %ymm0, %ymm0

    # Vector loop: process 4 doubles at a time
    # While r11 > 0, process 4 elements
    testq   %r11, %r11
    jz      .Lvec_done

.Lvec_loop:
    # Load 4 doubles from x (r8) and y (r9)
    vmovupd (%r8), %ymm1
    vmovupd (%r9), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %r8
    addq    $32, %r9
    subq    $4, %r11
    testq   %r11, %r11
    jg      .Lvec_loop

.Lvec_done:
    # Reduce the 4-lane ymm0 accumulator to a scalar in xmm0
    # Add upper 128 bits to lower 128 bits
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0

    # Now xmm0 has 2 doubles: [0] = lane0+lane2, [1] = lane1+lane3
    # Add the two doubles in xmm0
    movhlps %xmm0, %xmm1          # xmm1 = {hi, hi, lo, lo}
    vaddpd  %xmm0, %xmm1, %xmm0   # This gives {hi+lo, hi+lo, hi+lo, hi+lo}
    # The low double of xmm0 is now the sum

    # Scalar loop for remaining elements
    # r11 = n & ~3, so remaining = n - r11
    movq    %r10, %r12
    subq    %r11, %r12            # r12 = number of remaining scalar elements
    testq   %r12, %r12
    jz      .Lscalar_done

.Lscalar_loop:
    vmovsd  (%r8), %xmm1
    vmovsd  (%r9), %xmm2
    vmulpd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %r8
    addq    $8, %r9
    subq    $1, %r12
    testq   %r12, %r12
    jg      .Lscalar_loop

.Lscalar_done:
    vzeroupper
    ret

    .size dot, .-dot
