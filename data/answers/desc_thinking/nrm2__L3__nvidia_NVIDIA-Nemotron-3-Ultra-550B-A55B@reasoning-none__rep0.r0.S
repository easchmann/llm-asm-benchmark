.section .text
.global nrm2
.type nrm2, @function

# double nrm2(long n, const double *x)
# rdi = n, rsi = x
nrm2:
    # Handle n <= 0 (though spec says n >= 1)
    testq   %rdi, %rdi
    jle     .L_return_zero

    # Initialize accumulator to zero
    vxorpd  %ymm0, %ymm0, %ymm0       # ymm0 = sum[0..3]
    vxorpd  %ymm1, %ymm1, %ymm1       # ymm1 = sum[4..7]

    # Align pointer to 32-byte boundary for aligned loads
    movq    %rsi, %rax
    andq    $31, %rax
    jz      .L_aligned_start

    # Misaligned: process scalar elements until aligned
    subq    %rax, %rdi                # Adjust remaining count
    negq    %rax
    shrq    $3, %rax                  # Number of scalar elements to align (rax = (32 - offset)/8)
    jz      .L_vector_loop            # Should not happen if offset != 0

.L_scalar_align_loop:
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0       # Accumulate in low 64 bits of ymm0
    addq    $8, %rsi
    decq    %rax
    jnz     .L_scalar_align_loop

    testq   %rdi, %rdi
    jle     .L_reduce_accumulators

.L_aligned_start:
    # Main vector loop: process 4 elements per iteration (2 per ymm register)
.L_vector_loop:
    cmpq    $4, %rdi
    jl      .L_tail_loop

    # Load 4 doubles (32 bytes) into ymm2
    vmovapd (%rsi), %ymm2
    # Square
    vmulpd  %ymm2, %ymm2, %ymm2
    # Add to accumulators
    vaddpd  %ymm2, %ymm0, %ymm0

    addq    $32, %rsi
    subq    $4, %rdi
    jmp     .L_vector_loop

    # Process remaining 1-3 elements
.L_tail_loop:
    testq   %rdi, %rdi
    jz      .L_reduce_accumulators

    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %rsi
    decq    %rdi
    jmp     .L_tail_loop

    # Reduce ymm0 (4 elements) to scalar
.L_reduce_accumulators:
    # ymm0 = [s0, s1, s2, s3]
    # Extract high 128 bits to xmm1
    vextractf128 $1, %ymm0, %xmm1     # xmm1 = [s2, s3]
    # Add low and high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0       # xmm0 = [s0+s2, s1+s3]
    # Shuffle to add pairs: swap halves
    vperm2f128 $1, %ymm0, %ymm0, %ymm1 # Not needed, use xmm shuffle
    # Better: use haddpd or shuffle
    # haddpd xmm0, xmm0 -> [s0+s2 + s1+s3, ...] but haddpd is slow
    # Use shuffle and add
    vmovapd %xmm0, %xmm1
    vshufpd $0b01, %xmm0, %xmm1, %xmm1  # xmm1 = [s1+s3, s0+s2] (swap)
    vaddsd  %xmm1, %xmm0, %xmm0         # xmm0[0] = (s0+s2) + (s1+s3) = sum

    # Square root
    vsqrtsd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, %xmm0                # Return in xmm0
    ret

.L_return_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
