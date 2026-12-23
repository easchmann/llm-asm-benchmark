    .text
    .globl dot
    .type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    # Result returned in xmm0

    # Save original n in r12 for scalar loop
    movq    r12, rdi

    # Compute n & -4 for vector loop count
    movq    rax, rdi
    andq    rax, -4

    # Clear vector accumulator
    vpxor   ymm0, ymm0, ymm0

    # Vector loop: process 4 doubles per iteration while rax > 0
    testq   rax, rax
    jle     .Lskip_vector

.Lvec_loop:
    # Load x[i..i+3] and y[i..i+3], multiply, accumulate
    vmovupd ymm1, 32(%rsi)
    vmulpd  ymm1, ymm1, 32(%rdx)
    vaddpd  ymm0, ymm0, ymm1

    # Advance pointers by 4 doubles = 32 bytes
    addq    $32, %rsi
    addq    $32, %rdx

    # Decrement remaining count by 4
    subq    $4, %rax

    jg      .Lvec_loop

.Lskip_vector:
    # Reduce ymm0 to scalar in xmm0
    # ymm0 = [s0, s1, s2, s3]
    # Extract upper 128 bits
    vextractf128 xmm1, ymm0, 1
    # Extract lower 128 bits
    vextractf128 xmm0, ymm0, 0
    # Add upper and lower 128-bit halves
    vaddpd   xmm0, xmm0, xmm1

    # Now add the two remaining lanes (low 64 bits + high 64 bits of xmm0)
    # xmm0 = [sum_low, sum_high]
    # We want sum_low + sum_high
    vmovhlps xmm1, xmm0, xmm0
    vaddpd   xmm0, xmm0, xmm1

    # Scalar part: process remaining elements
    # Number of remaining = n & 3
    movl    r12d, r11d
    andl    $3, %r11d

    testl   r11d, r11d
    jle     .Lend_scalar

.Lscalar_loop:
    # Load x[i] and y[i], multiply, add
    vmovsd  xmm1, 0(%rsi)
    vmulsd  xmm1, xmm1, 0(%rdx)
    vaddsd  xmm0, xmm0, xmm1
    addq    $8, %rsi
    addq    $8, %rdx
    decl    %r11d
    jnz     .Lscalar_loop

.Lend_scalar:
    vzeroupper
    ret

    .size dot, .-dot
