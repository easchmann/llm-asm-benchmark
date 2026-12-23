.section .text
.global nrm2
.type nrm2, @function
nrm2:
    # rdi = n (long)
    # rsi = x (const double *)
    # Return: xmm0 = double

    testq   %rdi, %rdi
    jle     .Lreturn_zero

    # Zero four 256-bit accumulators (ymm0-ymm3)
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    # Main loop: process 16 doubles (4 YMM registers) per iteration
    movq    %rdi, %rcx
    shrq    $4, %rcx                # n / 16
    testq   %rcx, %rcx
    jz      .Lrem_16

.Lloop_16:
    vmovupd (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmovupd 96(%rsi), %ymm7

    vmulpd  %ymm4, %ymm4, %ymm4
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  %ymm7, %ymm7, %ymm7

    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    $128, %rsi              # 16 * 8 bytes
    decq    %rcx
    jnz     .Lloop_16

.Lrem_16:
    # Zero remainder accumulator (xmm5)
    vxorpd  %xmm5, %xmm5, %xmm5

    # Remainder handling: n % 16 elements
    andq    $15, %rdi
    jz      .Lhsum

    # Process 4 doubles per iteration (YMM)
    movq    %rdi, %rcx
    shrq    $2, %rcx                # / 4
    testq   %rcx, %rcx
    jz      .Lrem_4

.Lloop_4:
    vmovupd (%rsi), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $32, %rsi               # 4 * 8 bytes
    decq    %rcx
    jnz     .Lloop_4

.Lrem_4:
    andq    $3, %rdi                # remaining 0-3 elements
    jz      .Lhsum

    # Process 2 doubles per iteration (XMM) -> accumulate in xmm5
    movq    %rdi, %rcx
    shrq    $1, %rcx                # / 2
    andq    $1, %rdi                # rdi = rdi % 2 for last element
    testq   %rcx, %rcx
    jz      .Lrem_1

.Lloop_2:
    vmovupd (%rsi), %xmm4
    vmulpd  %xmm4, %xmm4, %xmm4
    vaddpd  %xmm4, %xmm5, %xmm5
    addq    $16, %rsi               # 2 * 8 bytes
    decq    %rcx
    jnz     .Lloop_2

.Lrem_1:
    testq   %rdi, %rdi
    jz      .Lhsum
    # Process last element (scalar) -> accumulate in xmm5
    vmovsd  (%rsi), %xmm4
    vmulsd  %xmm4, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm5, %xmm5

.Lhsum:
    # Horizontal sum of ymm0, ymm1, ymm2, ymm3 into ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    # Extract high 128 bits of ymm0
    vextractf128 $1, %ymm0, %xmm1

    # Add remainder sum (xmm5) to low 128 bits (xmm0)
    vaddpd  %xmm5, %xmm0, %xmm0

    # Add high 128 bits to low
    vaddpd  %xmm1, %xmm0, %xmm0

    # Horizontal add low 128: xmm0[63:0] += xmm0[127:64]
    vhaddpd %xmm0, %xmm0, %xmm0

    # Square root
    vsqrtsd %xmm0, %xmm0, %xmm0

    vzeroupper
    ret

.Lreturn_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

.size nrm2, .-nrm2
