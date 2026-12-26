    .text
    .globl nrm2
    .type  nrm2, @function

# double nrm2(long n, const double *x)
# rdi = n, rsi = x, result returned in xmm0
nrm2:
    # zero accumulators
    vxorpd      %ymm0, %ymm0, %ymm0     # vector accumulator 0 (4 doubles)
    vxorpd      %ymm1, %ymm1, %ymm1     # vector accumulator 1 (4 doubles)
    vxorpd      %xmm2, %xmm2, %xmm2     # scalar tail accumulator

    # split n into number of 8-element blocks and scalar remainder
    movq        %rdi, %rcx
    movq        %rdi, %rdx
    andq        $7, %rdx                # rdx = n & 7  (remainder elements)
    shrq        $3, %rcx                # rcx = n >> 3 (blocks of 8 doubles)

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
    vaddpd      %ymm1, %ymm0, %ymm0     # [a0+b0, a1+b1, a2+b2, a3+b3]
    vextractf128 $1, %ymm0, %xmm1        # [a2+b2, a3+b3]
    vaddpd      %xmm1, %xmm0, %xmm0     # [U, V], U+V = grand total
    vunpckhpd   %xmm0, %xmm0, %xmm1     # xmm1 = [V, V]
    vaddsd      %xmm1, %xmm0, %xmm0     # U + V = grand total

    # add scalar tail sum, take square root
    vaddsd      %xmm2, %xmm0, %xmm0
    vsqrtsd     %xmm0, %xmm0, %xmm0

    vzeroupper
    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
