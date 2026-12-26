    .text
    .globl nrm2
    .type  nrm2, @function

# double nrm2(long n, const double *x)
# rdi = n, rsi = x, result returned in xmm0
nrm2:
    # zero accumulators
    vxorpd      %ymm0, %ymm0, %ymm0     # vector acc 0 (4 doubles)
    vxorpd      %ymm1, %ymm1, %ymm1     # vector acc 1 (4 doubles)
    vxorpd      %xmm2, %xmm2, %xmm2     # scalar tail accumulator

    # split n into number of 4-element blocks and scalar remainder
    movq        %rdi, %rcx
    movq        %rdi, %rdx
    andq        $3, %rdx                # rdx = n & 3  (remainder elements)
    shrq        $2, %rcx                # rcx = n >> 2 (blocks of 4)

    testq       %rcx, %rcx
    je          .Ltail

.Lloop:
    vmovupd     (%rsi), %ymm3
    vmulpd      %ymm3, %ymm3, %ymm3
    vaddpd      %ymm3, %ymm0, %ymm0

    vmovupd     32(%rsi), %ymm4
    vmulpd      %ymm4, %ymm4, %ymm4
    vaddpd      %ymm4, %ymm1, %ymm1

    addq        $64, %rsi
    decq        %rcx
    jne         .Lloop

.Ltail:
    # scalar loop over remaining rdx elements
    testq       %rdx, %rdx
    je          .Lcombine
.Ltail_loop:
    vmovsd      (%rsi), %xmm3
    vmulsd      %xmm3, %xmm3, %xmm3
    vaddsd      %xmm3, %xmm2, %xmm2
    addq        $8, %rsi
    decq        %rdx
    jne         .Ltail_loop

.Lcombine:
    # horizontal reduction of the two vector accumulators
    vaddpd      %ymm1, %ymm0, %ymm0     # [s0+s4, s1+s5, s2+s6, s3+s7]
    vextractf128 $1, %ymm0, %xmm1        # [s2+s6, s3+s7]
    vaddpd      %xmm1, %xmm0, %xmm0     # [P, Q] where P, Q split the total
    vhaddpd     %xmm0, %xmm0, %xmm0     # low lane = P + Q = total sum

    # add scalar tail sum, take square root
    vaddsd      %xmm2, %xmm0, %xmm0
    vsqrtsd     %xmm0, %xmm0, %xmm0

    vzeroupper
    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
