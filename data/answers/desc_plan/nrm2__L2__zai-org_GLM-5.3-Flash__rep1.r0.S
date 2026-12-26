.globl nrm2
.text
# double nrm2(long n, const double *x)
# rdi = n, rsi = x
# Returns sqrt(sum of x[i]^2) in xmm0.

nrm2:
    # rax = number of full 8-element blocks
    movq    %rdi, %rax
    shr     $3, %rax

    # zero accumulators
    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator A
    vxorpd  %ymm1, %ymm1, %ymm1     # accumulator B

.Lmain_loop:
    testq   %rax, %rax
    jz      .Ltail_prep

    vmovupd (%rsi), %ymm2           # x[0..3]
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm3         # x[4..7]
    vmulpd  %ymm3, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1

    addq    $64, %rsi
    decq    %rax
    jnz     .Lmain_loop

.Ltail_prep:
    # fold accumulator B into A
    vaddpd  %ymm1, %ymm0, %ymm0

    # rax = remaining elements (n & 7)
    movq    %rdi, %rax
    andq    $7, %rax

    testq   %rax, %rax
    jz      .Lreduce

.Ltail_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    decq    %rax
    jnz     .Ltail_loop

.Lreduce:
    # horizontal sum of the 4 lanes of ymm0 into xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # lane0 = x0+x2, lane1 = x1+x3
    vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1 = lane1
    vaddsd  %xmm1, %xmm0, %xmm0     # total sum in lane0

.Lfinal:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret
