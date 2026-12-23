# double nrm2(long n, const double *x)
# Computes sqrt(sum(x[i]^2)).
#
# Strategy:
#   - vector main loop: 4 doubles per iteration with a YMM accumulator
#   - scalar tail loop: remaining n % 4 elements accumulated into a
#     SEPARATE scalar XMM accumulator (so scalar VEX ops can never
#     clobber the lanes of the vector accumulator)
#   - horizontal reduction done step by step, each intermediate value
#     confined to a single register, then sqrt via vsqrtsd

    .text
    .globl  nrm2
    .type   nrm2, @function

nrm2:
    # %rdi = n, %rsi = x
    vxorpd  %ymm0, %ymm0, %ymm0        # ymm0 = 4-lane accumulator {s0,s1,s2,s3}
    vxorpd  %xmm1, %xmm1, %xmm1        # xmm1 = scalar tail accumulator

    cmpq    $4, %rdi
    jb      .Ltail

.Lvec:
    vmovupd (%rsi), %ymm2              # load 4 doubles (unaligned OK)
    vmulpd  %ymm2, %ymm2, %ymm2        # square them
    vaddpd  %ymm2, %ymm0, %ymm0        # acc += squares
    addq    $32, %rsi
    subq    $4, %rdi
    cmpq    $4, %rdi
    jae     .Lvec

.Ltail:
    testq   %rdi, %rdi
    je      .Lreduce

.Ltail_loop:
    vmovsd  (%rsi), %xmm2              # xmm2 = x[i]
    vmulsd  %xmm2, %xmm2, %xmm2        # x*x
    vaddsd  %xmm2, %xmm1, %xmm1        # scalar accumulator += x*x
    addq    $8, %rsi
    decq    %rdi
    jne     .Ltail_loop

.Lreduce:
    # sum the four lanes of ymm0 plus the tail sum, all in the low lane
    vextractf128 $1, %ymm0, %xmm2      # xmm2 = {s2, s3}
    vaddpd  %xmm2, %xmm0, %xmm0        # xmm0 = {s0+s2, s1+s3}
    vunpckhpd %xmm0, %xmm0, %xmm3      # xmm3 = {s1+s3, s1+s3}
    vaddsd  %xmm1, %xmm0, %xmm0        # lane0 = (s0+s2) + tail
    vaddsd  %xmm3, %xmm0, %xmm0        # lane0 = full sum of squares
    vsqrtsd %xmm0, %xmm0, %xmm0        # xmm0 = sqrt(sum of squares)

    vzeroupper
    ret

    .size   nrm2, .-nrm2
