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
    vmovupd 16(%r8), %ymm1
    # Actually, we want to load from r8, not 16(%r8)
    # Let me correct: we need 256-bit load from r8
    # In GAS, for ymm we just use the memory operand without a specific size prefix
    # The instruction vmovupd with ymm destination infers 256-bit
    # Let me redo this properly

    # I'll restart the vector loop section with correct syntax
    # For 256-bit loads, we use:
    # vmovupd (%r8), %ymm1  -- but this might be ambiguous
    # Actually in AT&T syntax, for YMM registers, the instruction encoding is determined by the register type
    # So vmovupd (%r8), %ymm1 should work for 256-bit

    # Let me rewrite the whole thing cleanly

    jmp .Lstart

.Lvec_loop2:
    vmovupd (%r8), %ymm1
    vmovupd (%r9), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %r8
    addq    $32, %r9
    subq    $4, %r10
    testq   %r10, %r10
    jg      .Lvec_loop2
    jmp .Lvec_done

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
    # r10 = n & ~3, so remaining = n - r10
    movq    %rbx, %r11
    subq    %r10, %r11            # r11 = number of remaining scalar elements
    testq   %r11, %r11
    jz      .Lscalar_done

.Lscalar_loop:
    vmovsd  (%r8), %xmm1
    vmovsd  (%r9), %xmm2
    vmulpd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %r8
    addq    $8, %r9
    subq    $1, %r11
    testq   %r11, %r11
    jg      .Lscalar_loop

.Lscalar_done:
    vzeroupper
    ret

# Fix the initial section to jump correctly
.Lstart:
    # Check if we need vector loop
    testq   %r10, %r10
    jz      .Lvec_done
    jmp     .Lvec_loop2

    .size dot, .-dot
