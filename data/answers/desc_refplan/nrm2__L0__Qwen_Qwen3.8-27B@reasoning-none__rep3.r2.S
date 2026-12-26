	.text
	.globl nrm2
	.type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    # Return in xmm0

    # Save n in rcx, x pointer in r8
    movq    %rdi, %rcx      # rcx = n
    movq    %rsi, %r8       # r8 = x

    # Compute number of elements for vector part: n & -4
    movq    %rcx, %rdx
    andq    $-4, %rdx

    # Clear ymm0 for accumulation
    vpxor   %ymm0, %ymm0, %ymm0

    # Vector loop: process 4 doubles per iteration
    testq   %rdx, %rdx
    jle     .scalar_start

    .vector_loop:
    # Load 4 doubles
    vmovupd (%r8), %ymm1
    # Square each element
    vmulpd  %ymm1, %ymm1, %ymm1
    # Add to accumulator
    vaddpd  %ymm1, %ymm0, %ymm0

    # Advance pointer by 32 bytes (4 * 8)
    addq    $32, %r8
    # Decrement element count by 4
    subq    $4, %rdx
    jg      .vector_loop

    # Reduce ymm0 (4 doubles) to scalar in xmm0
    # ymm0 = [s0, s1, s2, s3]
    # Extract upper 128 bits into xmm1: [s2, s3]
    vextractf128 $1, %ymm0, %xmm1
    # Add: xmm0 = [s0+s2, s1+s3]
    vaddpd  %xmm1, %xmm0, %xmm0

    # Now add the two elements in xmm0
    # Shuffle to get [s1+s3, s0+s2]
    vshufpd $1, %xmm0, %xmm0, %xmm1
    # Add: xmm0 = [s0+s1+s2+s3, ...]
    vaddpd  %xmm1, %xmm0, %xmm0

    .scalar_start:
    # Scalar part: process remaining elements (n % 4)
    # r8 already points to x + (n & -4) * 8
    movq    %rcx, %rdx
    andq    $3, %rdx

    testq   %rdx, %rdx
    je      .sqrt_start

    .scalar_loop:
    vmovsd  (%r8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %r8
    subq    $1, %rdx
    jg      .scalar_loop

    .sqrt_start:
    # Compute square root of the accumulated sum
    vsqrtsd %xmm0, %xmm0, %xmm0
    # Clear YMM high bits to avoid frequency penalty
    vzeroupper
    ret

    .size nrm2, .-nrm2
