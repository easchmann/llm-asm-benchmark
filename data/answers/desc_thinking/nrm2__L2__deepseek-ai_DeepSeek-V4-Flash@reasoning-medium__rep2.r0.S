    .text
    .globl nrm2
    .type nrm2, @function
    .p2align 4
nrm2:
    # rdi = n, rsi = x
    vxorpd %ymm0, %ymm0, %ymm0      # sum = 0.0
    xorl %edx, %edx                # i = 0
    movq %rdi, %r8
    subq $4, %r8                   # r8 = n - 4
    testq %r8, %r8
    jl .Lremainder                 # if n < 4, skip vector loop

.Lloop:
    vmovupd (%rsi,%rdx,8), %ymm1   # load 4 doubles
    vmulpd %ymm1, %ymm1, %ymm1     # square each element
    vaddpd %ymm1, %ymm0, %ymm0     # accumulate squares
    addq $4, %rdx
    cmpq %r8, %rdx
    jle .Lloop

.Lremainder:
    # reduce 4-lane sum to scalar
    vextractf128 $1, %ymm0, %xmm1  # xmm1 = high 128 bits (lanes 2,3)
    vaddpd %xmm1, %xmm0, %xmm0     # xmm0 = [lane0+lane2, lane1+lane3]
    vunpckhpd %xmm0, %xmm0, %xmm1 # xmm1 = [xmm0[1], xmm0[1]]
    vaddsd %xmm1, %xmm0, %xmm0     # xmm0[0] = sum of all lanes

    # handle remaining elements (0,1,2,3)
    cmpq %rdi, %rdx
    jge .Lsqrt
.Lremainder_loop:
    vmovsd (%rsi,%rdx,8), %xmm1    # load double
    vmulsd %xmm1, %xmm1, %xmm1     # square
    vaddsd %xmm1, %xmm0, %xmm0     # add to scalar sum
    incq %rdx
    cmpq %rdi, %rdx
    jl .Lremainder_loop

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0    # sqrt(final sum)
    vzeroupper
    ret
    .size nrm2, .-nrm2
