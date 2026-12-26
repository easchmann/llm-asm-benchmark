    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # Arguments:
    # rdi = n (long)
    # rsi = x (const double *)

    vxorpd  %xmm0, %xmm0, %xmm0      # Initialize sum to 0.0

    # Check if n < 4 to handle small arrays with scalar code
    cmpq    $4, %rdi
    jl      .Lhandle_scalar

    # Prepare for vector loop
    vpxor   %ymm1, %ymm1, %ymm1      # ymm1 = 0 (accumulator 1)
    vpxor   %ymm2, %ymm2, %ymm2      # ymm2 = 0 (accumulator 2)
    
    # Calculate loop count for 2x unrolled loop (processes 8 doubles per iter)
    # If we unroll by 2 (2 AVX registers), we process 8 elements per iteration.
    
    # Let's stick to processing 4 elements per iteration for simplicity and robustness.
    
    movq    %rdi, %rcx                # rcx = n
    shrq    $2, %rcx                  # rcx = n / 4 (count of 4-double chunks)
    andq    $3, %rdi                  # rdi = n % 4 (remainder count)

    vpxor   %ymm3, %ymm3, %ymm3      # ymm3 = 0 (accumulator 3)

.Lvector_loop:
    vmovupd (%rsi), %ymm4             # Load 4 doubles
    vmulpd  %ymm4, %ymm4, %ymm4       # Square them
    
    # Distribute adds to minimize latency dependency chains
    vextractf128 $0, %ymm4, %xmm5     # Low 2 doubles
    vextractf128 $1, %ymm4, %xmm6     # High 2 doubles
    
    vaddpd  %xmm5, %xmm1, %xmm1       # Add low to acc1
    vaddpd  %xmm6, %xmm2, %xmm2       # Add high to acc2
    
    addq    $32, %rsi                 # ptr += 4 doubles (32 bytes)
    decq    %rcx
    jnz     .Lvector_loop

    # Reduce vector accumulators
    vaddpd  %ymm2, %ymm1, %ymm1       # Combine acc2 into acc1
    
    # Horizontal sum of ymm1 into xmm0
    vextractf128 $1, %ymm1, %xmm5     # High 128 -> xmm5
    vaddpd  %xmm5, %xmm1, %xmm1       # Sum 128-bit halves
    vunpckhpd %xmm1, %xmm1, %xmm5     # Move high double of xmm1 to low of xmm5
    vaddsd  %xmm5, %xmm0, %xmm0       # Add to running total (requires xmm0 to be 0)
    
    # Clean up AVX state
    vzeroupper
    
.Lhandle_scalar:
    # rdi holds remainder count (n % 4) if we came from vector path,
    # or original n if we jumped here initially.
    
    # Check if there's any work to do
    testq   %rdi, %rdi
    jz      .Lfinish

.Lscalar_loop:
    vmovsd  (%rsi), %xmm1             # Load x[i]
    vmulsd  %xmm1, %xmm1, %xmm1       # x[i]^2
    vaddsd  %xmm1, %xmm0, %xmm0       # s += x[i]^2
    addq    $8, %rsi                  # ptr++
    decq    %rdi
    jnz     .Lscalar_loop

.Lfinish:
    vsqrtsd %xmm0, %xmm0, %xmm0       # return sqrt(s)
    ret

    .size nrm2, .-nrm2
