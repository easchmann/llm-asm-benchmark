    .globl dot
    .text
    .p2align 4
dot:
    # %rdi = n
    # %rsi = x
    # %rdx = y
    # Returns in %xmm0

    movq    %rdi, %rax
    andq    $-16, %rax
    subq    %rax, %rdi            # %rdi = remainder (0..15)
    movq    %rax, %rcx            # %rcx = elements for main loop (multiple of 16)

    # Initialize 4 vector accumulators to zero
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    # Skip main loop if no full 16-element iterations
    testq   %rcx, %rcx
    jz      .Lreduce

.Lmain_loop:
    vmovupd (%rsi), %ymm4
    vmulpd  (%rdx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm4
    vmulpd  32(%rdx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    vmovupd 64(%rsi), %ymm4
    vmulpd  64(%rdx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    vmovupd 96(%rsi), %ymm4
    vmulpd  96(%rdx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    addq    $128, %rsi
    addq    $128, %rdx
    subq    $16, %rcx
    jnz     .Lmain_loop

.Lreduce:
    # Horizontal reduction: combine 4 accumulators into one
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    # ymm0 = [s0, s1, s2, s3], compute s0+s1+s2+s3
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0    # xmm0 = [s0+s2, s1+s3]
    haddpd  %xmm0, %xmm0            # xmm0 = [s0+s1+s2+s3, ...]

    # Handle remainder (0..15 elements)
    testq   %rdi, %rdi
    jz      .Ldone

.Lremainder:
    movsd   (%rsi), %xmm1
    mulsd   (%rdx), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lremainder

.Ldone:
    ret
