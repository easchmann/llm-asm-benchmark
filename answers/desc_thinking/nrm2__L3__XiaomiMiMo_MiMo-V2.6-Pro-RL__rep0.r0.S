    .text
    .globl  nrm2
    .type   nrm2, @function
    .p2align 4

# double nrm2(long n, const double *x)
#   System V AMD64: rdi = n, rsi = x, result in xmm0.
#
# Computes sqrt(sum_i x[i]*x[i]).
#
# Strategy:
#   - main loop: 16 elements per iteration, 4 independent ymm accumulators
#     (one vaddpd per accumulator per iteration -> nice dependency latency)
#   - remainder handled with 8 / 4 / 2 / 1 element blocks
#   - final reduction: ymm0 = acc0+acc1+acc2+acc3, add tail accumulators,
#     horizontal sum, square root
#
# ACCUMULATORS:
#   ymm0..ymm3 : main accumulators (4 doubles each)
#   ymm4       : accumulator for the 4-element tail
#   xmm5       : accumulator for the 2- and 1-element tails
#   ymm6..ymm9 : scratch / data
#
nrm2:
    testq   %rdi, %rdi
    jle     .Lzero                      # n <= 0 -> return 0.0

    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1
    vpxor   %ymm2, %ymm2, %ymm2
    vpxor   %ymm3, %ymm3, %ymm3
    vpxor   %ymm4, %ymm4, %ymm4
    vpxor   %ymm5, %ymm5, %ymm5

    movq    %rdi, %rcx
    shrq    $4, %rcx                    # number of 16-element blocks
    andq    $15, %rdi                   # remaining elements (0..15)

    testq   %rcx, %rcx
    je      .Lrest8

    .p2align 4
.Lloop16:
    vmovupd (%rsi),      %ymm6
    vmovupd 32(%rsi),    %ymm7
    vmovupd 64(%rsi),    %ymm8
    vmovupd 96(%rsi),    %ymm9
    addq    $128, %rsi

    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  %ymm7, %ymm7, %ymm7
    vmulpd  %ymm8, %ymm8, %ymm8
    vmulpd  %ymm9, %ymm9, %ymm9

    vaddpd  %ymm6, %ymm0, %ymm0
    vaddpd  %ymm7, %ymm1, %ymm1
    vaddpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm9, %ymm3, %ymm3

    decq    %rcx
    jnz     .Lloop16

.Lrest8:
    cmpq    $8, %rdi
    jb      .Ltail4
    vmovupd (%rsi),      %ymm6
    vmovupd 32(%rsi),    %ymm7
    addq    $64, %rsi
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  %ymm7, %ymm7, %ymm7
    vaddpd  %ymm6, %ymm0, %ymm0
    vaddpd  %ymm7, %ymm1, %ymm1
    subq    $8, %rdi

.Ltail4:
    cmpq    $4, %rdi
    jb      .Ltail2
    vmovupd (%rsi),      %ymm6
    addq    $32, %rsi
    vmulpd  %ymm6, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4
    subq    $4, %rdi

.Ltail2:
    cmpq    $2, %rdi
    jb      .Ltail1
    vmovupd (%rsi),      %xmm6
    addq    $16, %rsi
    vmulpd  %xmm6, %xmm6, %xmm6
    vaddpd  %xmm6, %xmm5, %xmm5
    subq    $2, %rdi

.Ltail1:
    testq   %rdi, %rdi
    jz      .Lreduce
    vmovsd  (%rsi),      %xmm6
    vmulsd  %xmm6, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5

.Lreduce:
    vaddpd      %ymm1, %ymm0, %ymm0     # acc0 + acc1
    vaddpd      %ymm2, %ymm0, %ymm0     #   + acc2
    vaddpd      %ymm3, %ymm0, %ymm0     #   + acc3
    vaddpd      %ymm4, %ymm0, %ymm0     #   + 4-element tail acc

    vextractf128 $1, %ymm0, %xmm6       # upper 2 lanes
    vaddpd      %xmm6, %xmm0, %xmm0     # 2 partial sums
    vaddpd      %xmm5, %xmm0, %xmm0     # + 2/1-element tail acc

    vpermilpd   $1, %xmm0, %xmm6        # swap the two lanes
    vaddsd      %xmm6, %xmm0, %xmm0     # full sum in the low lane

    vsqrtsd     %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

.Lzero:
    vxorpd  %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size   nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
