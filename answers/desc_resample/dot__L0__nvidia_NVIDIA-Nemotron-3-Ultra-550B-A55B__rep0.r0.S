.text
.globl dot
.type dot, @function
dot:
    # rdi = n, rsi = x, rdx = y
    # Save n in r8 (caller-saved)
    movq    %rdi, %r8

    # Main loop: process 16 doubles (4 YMM registers) per iteration
    movq    %r8, %rcx
    shrq    $4, %rcx            # rcx = n / 16
    testq   %rcx, %rcx
    jz      .L_remainder_16

    # Zero 4 accumulators
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

.L_loop_16:
    # Load 4 vectors from x
    vmovupd (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmovupd 96(%rsi), %ymm7

    # Load 4 vectors from y
    vmovupd (%rdx), %ymm8
    vmovupd 32(%rdx), %ymm9
    vmovupd 64(%rdx), %ymm10
    vmovupd 96(%rdx), %ymm11

    # Multiply
    vmulpd  %ymm8, %ymm4, %ymm4
    vmulpd  %ymm9, %ymm5, %ymm5
    vmulpd  %ymm10, %ymm6, %ymm6
    vmulpd  %ymm11, %ymm7, %ymm7

    # Accumulate
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    # Advance pointers (16 doubles * 8 bytes = 128 bytes)
    addq    $128, %rsi
    addq    $128, %rdx

    decq    %rcx
    jnz     .L_loop_16

    # Combine the 4 accumulators into ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

.L_remainder_16:
    # Handle remaining elements (n % 16)
    movq    %r8, %rcx
    andq    $15, %rcx           # rcx = n % 16
    jz      .L_hsum

    # Process remainder in chunks of 4 doubles (YMM)
    movq    %rcx, %rax
    shrq    $2, %rax            # rax = number of YMM chunks (0..3)
    testq   %rax, %rax
    jz      .L_scalar_loop

.L_loop_4:
    vmovupd (%rsi), %ymm4
    vmovupd (%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rax
    jnz     .L_loop_4

.L_scalar_loop:
    # Process final 0..3 doubles
    andq    $3, %rcx            # rcx = n % 4
    jz      .L_hsum

.L_scalar:
    vmovsd  (%rsi), %xmm4
    vmovsd  (%rdx), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0 # Accumulate into low lane of ymm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .L_scalar

.L_hsum:
    # Horizontal sum of 4 doubles in ymm0
    # ymm0 = [s0, s1, s2, s3]
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [s2, s3]
    vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = [s0+s2, s1+s3]
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0 = [s0+s1+s2+s3, s0+s1+s2+s3]
    # Result is in low 64 bits of xmm0 (which is return register)
    ret

.size dot, .-dot
