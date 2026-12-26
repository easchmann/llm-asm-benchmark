.section .text
.globl nrm2
.type nrm2, @function
nrm2:
    # rdi = n (long), rsi = x (const double*)
    # Returns sqrt(sum(x[i]*x[i])) in xmm0

    test    %rdi, %rdi
    jz      .Lzero

    # Four 256-bit accumulators for ILP
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    # Main loop: process 16 elements (4 YMM registers) per iteration
    cmp     $16, %rdi
    jl      .Lremainder

.Loop16:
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

    add     $128, %rsi
    sub     $16, %rdi
    cmp     $16, %rdi
    jge     .Loop16

.Lremainder:
    # Combine the four accumulators into ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    # Process remainder 8 elements (two YMM loads)
    cmp     $8, %rdi
    jl      .Lrem4
    vmovupd (%rsi), %ymm1
    vmovupd 32(%rsi), %ymm2
    vmulpd  %ymm1, %ymm1, %ymm1
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    add     $64, %rsi
    sub     $8, %rdi

.Lrem4:
    # Process remainder 4 elements (one YMM load)
    cmp     $4, %rdi
    jl      .Lrem2
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $32, %rsi
    sub     $4, %rdi

.Lrem2:
    # Process remainder 2 elements (one XMM load)
    cmp     $2, %rdi
    jl      .Lrem1
    vmovupd (%rsi), %xmm1
    vmulpd  %xmm1, %xmm1, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0   # add to low 128 bits of ymm0
    add     $16, %rsi
    sub     $2, %rdi

.Lrem1:
    # Process remainder 1 element
    test    %rdi, %rdi
    jz      .Lhsum
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lhsum:
    # Horizontal sum of ymm0 (4 doubles) -> xmm0[0]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   # xmm0[0] = sum of all 4 lanes

    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

.Lzero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
