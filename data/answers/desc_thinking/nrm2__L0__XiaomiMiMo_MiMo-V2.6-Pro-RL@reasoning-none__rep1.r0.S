    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # Arguments:
    #   n (rdi) -> long integer
    #   *x (rsi) -> pointer to double array
    
    # Zero out accumulator YMM0 (for sum of squares)
    vpxor   %ymm0, %ymm0, %ymm0
    # Zero out accumulator YMM1 (for sum of squares of next 4 doubles)
    vpxor   %ymm1, %ymm1, %ymm1
    
    # Check if n is large enough to warrant vector processing
    cmpq    $8, %rdi
    jl      .Lremainder

    # Save original n count
    movq    %rdi, %rcx
    
    # Calculate number of iterations for 8-double (256-bit) blocks
    # We use 8 doubles at a time to allow for 2 independent accumulators (YMM0, YMM1)
    shrq    $3, %rcx        # rcx = n / 8
    andq    $-8, %rdi       # rdi = original n % 8 (for the tail loop)

.Lvector_loop:
    # Load 4 doubles (256-bit) into YMM2
    vmovupd (%rsi), %ymm2
    # Load next 4 doubles (256-bit) into YMM3
    vmovupd 32(%rsi), %ymm3
    
    # Square and accumulate
    # FMA (Fused Multiply-Add) reduces rounding errors and improves performance
    # ymm0 = ymm0 + (ymm2 * ymm2)
    vfmadd231pd %ymm2, %ymm2, %ymm0
    # ymm1 = ymm1 + (ymm3 * ymm3)
    vfmadd231pd %ymm3, %ymm3, %ymm1
    
    addq    $64, %rsi       # Advance pointer by 8 doubles (64 bytes)
    decq    %rcx
    jg      .Lvector_loop

.Lremainder:
    # Combine the two vector accumulators
    # ymm0 = ymm0 + ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    
    # Horizontal reduction of YMM0 to get a single scalar sum
    # Extract upper 128 bits (xmm1) and lower 128 bits (xmm0)
    vextractf128 $1, %ymm0, %xmm1
    # Add lower 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0
    
    # Horizontal add within xmm0
    # xmm0 = [a, b] where a and b are 64-bit doubles
    # Shuffle to get [b, a]
    vunpckhpd %xmm0, %xmm0, %xmm1
    # Add [a, b] + [b, a] -> [a+b, a+b]
    vaddsd  %xmm1, %xmm0, %xmm0

    # Process remaining elements (n < 8)
    testq   %rdi, %rdi
    jz      .Lsqrt

.Lscalar_loop:
    vmovsd  (%rsi), %xmm1
    vfmadd231sd %xmm1, %xmm1, %xmm0
    addq    $8, %rsi
    decq    %rdi
    jg      .Lscalar_loop

.Lsqrt:
    # Compute square root of the accumulated sum
    vsqrtsd %xmm0, %xmm0, %xmm0
    
    ret

    .section .note.GNU-stack,"",@progbits
