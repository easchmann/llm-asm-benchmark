.globl nrm2
.type nrm2, @function
nrm2:
    # rdi = n (long), rsi = x (const double *)
    # Return value in xmm0

    testq   %rdi, %rdi
    jle     .Lzero

    # Zero four YMM accumulators for unrolled loop (16 doubles per iteration)
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    movq    %rdi, %rcx
    shrq    $4, %rcx              # rcx = n / 16
    je      .Lvec4_loop           # Skip 16-element loop if n < 16

.Lvec16_loop:
    # Load 16 doubles (4 YMM registers)
    vmovupd 0(%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmovupd 96(%rsi), %ymm7

    # Square
    vmulpd  %ymm4, %ymm4, %ymm4
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  %ymm7, %ymm7, %ymm7

    # Accumulate
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    $128, %rsi            # Advance pointer by 16 * 8 bytes
    decq    %rcx
    jne     .Lvec16_loop

# Combine the four partial sums into ymm0
.Lvec4_loop:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    # Process remaining 4-element chunks (n % 16)
    movq    %rdi, %rcx
    andq    $15, %rcx             # rcx = n % 16
    shrq    $2, %rcx              # rcx = (n % 16) / 4
    je      .Lhorizontal_sum

.Lvec4_remainder_loop:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rsi
    decq    %rcx
    jne     .Lvec4_remainder_loop

# Horizontal sum of ymm0 (4 doubles) -> xmm0
.Lhorizontal_sum:
    vextractf128 $1, %ymm0, %xmm1     # High 128 bits to xmm1
    vaddpd       %xmm1, %xmm0, %xmm0  # Add high to low
    vhaddpd      %xmm0, %xmm0, %xmm0  # Horizontal add low 128 bits

    # Process remaining 1-3 elements (n % 4)
    andq    $3, %rdi
    je      .Lsqrt

.Lscalar_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    decq    %rdi
    jne     .Lscalar_loop

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret

.Lzero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
