.section .text
.globl nrm2
.type nrm2, @function
nrm2:
    # Zero the four YMM accumulators
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    # Main vector loop: process 16 doubles (4 YMM vectors) per iteration
.Lmain_loop:
    cmpq    $16, %rdi
    jl      .Lrem_loop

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

    addq    $128, %rsi
    subq    $16, %rdi
    jmp     .Lmain_loop

    # Remainder vector loop: process 4 doubles (1 YMM vector) per iteration
.Lrem_loop:
    cmpq    $4, %rdi
    jl      .Lscalar_loop

    vmovupd (%rsi), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    addq    $32, %rsi
    subq    $4, %rdi
    jmp     .Lrem_loop

    # Scalar loop: process 1 double per iteration
.Lscalar_loop:
    testq   %rdi, %rdi
    je      .Lreduction

    vmovsd  (%rsi), %xmm4
    vmulsd  %xmm4, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0   # accumulate into low lane of ymm0

    addq    $8, %rsi
    decq    %rdi
    jmp     .Lscalar_loop

    # Horizontal reduction of the four YMM accumulators
.Lreduction:
    vaddpd  %ymm0, %ymm1, %ymm1   # ymm1 = ymm0 + ymm1
    vaddpd  %ymm2, %ymm3, %ymm3   # ymm3 = ymm2 + ymm3
    vaddpd  %ymm3, %ymm1, %ymm1   # ymm1 = ymm1 + ymm3 (4 partial sums)

    vextractf128 $0, %ymm1, %xmm0  # low  128 bits
    vextractf128 $1, %ymm1, %xmm2  # high 128 bits
    vaddpd       %xmm2, %xmm0, %xmm0  # xmm0 holds two sums

    vhaddpd      %xmm0, %xmm0, %xmm0  # both lanes hold total sum
    vsqrtsd      %xmm0, %xmm0, %xmm0  # sqrt(total) in low lane

    ret

.size nrm2, .-nrm2
