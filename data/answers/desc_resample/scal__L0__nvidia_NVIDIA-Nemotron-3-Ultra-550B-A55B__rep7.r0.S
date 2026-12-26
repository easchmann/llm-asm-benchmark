    .text
    .globl scal
    .type scal, @function
scal:
    # System V AMD64 ABI calling convention:
    # RDI = n (long)
    # XMM0 = a (double)
    # RSI = x (double *)

    testq   %rdi, %rdi            # Check if n <= 0 (though n >= 1 per spec)
    jle     .Lend

    vbroadcastsd %xmm0, %ymm0     # Broadcast scalar 'a' to all 4 lanes of YMM0 (AVX2)

    movq    %rdi, %rcx            # Copy n to RCX for vector loop counter
    shrq    $2, %rcx              # RCX = n / 4 (number of 256-bit iterations)
    andq    $3, %rdi              # RDI = n % 4 (remaining scalar elements)

    testq   %rcx, %rcx
    jz      .Lremainder           # Skip vector loop if n < 4

.Lvector_loop:
    vmulpd  (%rsi), %ymm0, %ymm1  # Load 4 doubles, multiply by 'a', result in YMM1
    vmovupd %ymm1, (%rsi)         # Store 4 doubles back to memory (unaligned)
    addq    $32, %rsi             # Advance pointer by 4 * 8 = 32 bytes
    decq    %rcx
    jnz     .Lvector_loop

.Lremainder:
    testq   %rdi, %rdi
    jz      .Lend                 # No remainder elements

.Lscalar_loop:
    vmulsd  (%rsi), %xmm0, %xmm1  # Load 1 double, multiply by 'a', result in XMM1
    vmovsd  %xmm1, (%rsi)         # Store 1 double back to memory
    addq    $8, %rsi              # Advance pointer by 8 bytes
    decq    %rdi
    jnz     .Lscalar_loop

.Lend:
    vzeroupper                    # Clean upper YMM state for SSE compatibility
    ret

    .size scal, .-scal
