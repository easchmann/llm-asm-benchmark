.section .text
.globl nrm2
.type nrm2, @function
.align 16
nrm2:
    # rdi = n (long), rsi = x (const double*)
    # Return value in xmm0 (double)

    # Initialize xmm0 to 0 for scalar-only path
    vxorpd  %xmm0, %xmm0, %xmm0

    # Check if n < 16, jump to scalar loop
    movq    %rdi, %rcx
    shrq    $4, %rcx          # rcx = n / 16
    jz      .L_scalar_start

    # Initialize four YMM accumulators to zero
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

.L_vector_loop:
    # Load 4 doubles (32 bytes) into each of four YMM registers
    vmovupd (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmovupd 96(%rsi), %ymm7

    # Square each element
    vmulpd  %ymm4, %ymm4, %ymm4
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  %ymm7, %ymm7, %ymm7

    # Accumulate
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    $128, %rsi        # advance pointer by 16 doubles (128 bytes)
    decq    %rcx
    jnz     .L_vector_loop

    # Combine the four accumulators into ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    # Horizontal sum of ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0    # xmm0[0] now holds the total sum

.L_scalar_start:
    # Process remainder elements (n % 16)
    movq    %rdi, %rdx
    andq    $15, %rdx             # rdx = n % 16
    testq   %rdx, %rdx
    jz      .L_sqrt

    movq    %rdx, %rcx            # loop counter

.L_scalar_loop:
    vmovsd  (%rsi), %xmm1         # load one double
    vmulsd  %xmm1, %xmm1, %xmm1   # square
    vaddsd  %xmm1, %xmm0, %xmm0   # accumulate into xmm0[0]
    addq    $8, %rsi
    decq    %rcx
    jnz     .L_scalar_loop

.L_sqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0   # sqrt of the sum
    vzeroupper                    # clean up YMM state
    ret

.size nrm2, .-nrm2
