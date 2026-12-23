.section .text
.globl nrm2
.type nrm2, @function
nrm2:
    # rdi = n (count), rsi = x (pointer)
    # Return sqrt(sum(x[i]*x[i])) in xmm0

    # Zero 4 YMM accumulators
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

.Lloop16:
    cmpq    $16, %rdi
    jl      .Lloop16_end

    # Load 16 doubles (4 YMM registers)
    vmovupd (%rsi), %ymm4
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

    addq    $128, %rsi      # 16 * 8 bytes
    subq    $16, %rdi
    jmp     .Lloop16

.Lloop16_end:
    # Combine 4 YMM accumulators into ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    # Horizontal sum of ymm0 -> xmm0 (low 64 bits)
    vextractf128 $1, %ymm0, %xmm1   # High 128 bits
    vaddpd       %xmm1, %xmm0, %xmm0 # Add high to low
    vhaddpd      %xmm0, %xmm0, %xmm0 # Horizontal add pairs -> sum in low 64 bits

    # Handle remainder (0-15 elements)
    testq   %rdi, %rdi
    jz      .Lsqrt

    cmpq    $8, %rdi
    jl      .Lrem4

    # 8 elements
    vmovupd (%rsi), %ymm1
    vmovupd 32(%rsi), %ymm2
    vmulpd  %ymm1, %ymm1, %ymm1
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd       %xmm2, %xmm1, %xmm1
    vhaddpd      %xmm1, %xmm1, %xmm1
    vaddsd       %xmm1, %xmm0, %xmm0
    addq    $64, %rsi
    subq    $8, %rdi

.Lrem4:
    cmpq    $4, %rdi
    jl      .Lrem2

    # 4 elements
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd       %xmm2, %xmm1, %xmm1
    vhaddpd      %xmm1, %xmm1, %xmm1
    vaddsd       %xmm1, %xmm0, %xmm0
    addq    $32, %rsi
    subq    $4, %rdi

.Lrem2:
    cmpq    $2, %rdi
    jl      .Lrem1

    # 2 elements
    vmovupd (%rsi), %xmm1
    vmulpd  %xmm1, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $16, %rsi
    subq    $2, %rdi

.Lrem1:
    cmpq    $1, %rdi
    jl      .Lsqrt

    # 1 element
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
