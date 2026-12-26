.text
.globl nrm2
.type nrm2, @function
nrm2:
    # RDI = n (long), RSI = x (const double*)
    # Return value in XMM0 (double)

    # Compute vector loop count (n/4) in RCX
    movq    %rdi, %rcx
    shrq    $2, %rcx

    # Compute remainder count (n%4) in RDX
    movq    %rdi, %rdx
    andq    $3, %rdx

    # Zero vector accumulator (YMM0)
    vxorpd  %ymm0, %ymm0, %ymm0

    # Skip vector loop if n < 4
    testq   %rcx, %rcx
    jz      .Lreduce

.Lvec_loop:
    # Load 4 doubles (unaligned)
    vmovupd (%rsi), %ymm1
    # Square
    vmulpd  %ymm1, %ymm1, %ymm1
    # Accumulate
    vaddpd  %ymm1, %ymm0, %ymm0
    # Advance pointer by 32 bytes (4 * 8)
    addq    $32, %rsi
    # Decrement counter and loop
    decq    %rcx
    jnz     .Lvec_loop

.Lreduce:
    # Horizontal reduction of YMM0 -> XMM0[0]
    # Extract high 128 bits to XMM1
    vextractf128 $1, %ymm0, %xmm1
    # Add low and high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0
    # Horizontal add within XMM0: xmm0[0] += xmm0[1]
    vhaddpd %xmm0, %xmm0, %xmm0

    # Skip scalar loop if remainder == 0
    testq   %rdx, %rdx
    jz      .Lsqrt

.Lscalar_loop:
    # Load scalar double
    vmovsd  (%rsi), %xmm1
    # Square
    vmulsd  %xmm1, %xmm1, %xmm1
    # Accumulate into low lane of XMM0
    vaddsd  %xmm1, %xmm0, %xmm0
    # Advance pointer by 8 bytes
    addq    $8, %rsi
    # Decrement counter and loop
    decq    %rdx
    jnz     .Lscalar_loop

.Lsqrt:
    # Square root of the accumulated sum (low 64 bits of XMM0)
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
