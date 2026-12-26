    .globl dot
    .type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    # Returns result in xmm0

    movq    %rdi, %rax        # rax = n mod 4 (remainder count)
    andq    $3, %rax
    movq    %rdi, %rcx        # rcx = n / 4 (main loop iteration count)
    shrq    $2, %rcx

    # Initialize 256-bit accumulator to zero
    vpxor   %ymm0, %ymm0, %ymm0

    # Main loop: process 4 doubles per iteration using AVX
1:  vmovupd (%rsi), %ymm1        # ymm1 = x[i..i+3]
    vmulpd  (%rdx), %ymm1, %ymm1 # ymm1 = y[i..i+3] * x[i..i+3]
    vaddpd  %ymm1, %ymm0, %ymm0  # acc += ymm1
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     1b

    # Partial horizontal reduction: ymm0 -> xmm0
    # ymm0 = [s0, s1, s2, s3], result: xmm0 = [s0+s2, s1+s3]
    vextractf128 $1, %ymm0, %xmm1  # xmm1 = upper half of ymm0
    vaddpd  %xmm1, %xmm0, %xmm0    # xmm0 = lower + upper

    # Handle remainder (0 to 3 scalar elements)
2:  vmovsd  (%rsi), %xmm1       # xmm1 = x[i]
    vmulsd  (%rdx), %xmm1, %xmm1 # xmm1 = x[i] * y[i]
    vaddsd  %xmm1, %xmm0, %xmm0  # acc += x[i]*y[i]
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rax
    jnz     2b

    # Final horizontal reduction: xmm0[0] + xmm0[1]
    vshufpd $1, %xmm0, %xmm0, %xmm1  # xmm1 = [xmm0[1], xmm0[0]]
    vaddpd  %xmm1, %xmm0, %xmm0      # xmm0 = [total, total]

    vzeroupper
    ret

    .size dot, .-dot
