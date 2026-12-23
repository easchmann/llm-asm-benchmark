    .text
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    # rdi = n, rsi = x; result returned in xmm0
    vxorpd  %ymm0, %ymm0, %ymm0       # ymm0 = accumulator of squares = 0
    movq    %rdi, %rax
    andq    $-4, %rax                 # rax = n rounded down to a multiple of 4
    xorl    %ecx, %ecx                # rcx = i = 0

    # Vector loop: process 4 doubles per iteration
.Lvec:
    cmpq    %rax, %rcx
    jae     .Lreduce
    vmovupd (%rsi,%rcx,8), %ymm1      # load x[i..i+3] (unaligned)
    vmulpd  %ymm1, %ymm1, %ymm1       # square each lane
    vaddpd  %ymm1, %ymm0, %ymm0       # accumulate
    addq    $4, %rcx
    jmp     .Lvec

    # Reduce the 4 lanes of ymm0 into the low lane of xmm0
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1     # xmm1 = high 128 bits of ymm0
    vaddpd  %xmm1, %xmm0, %xmm0       # fold high half into low half
    vunpckhpd %xmm0, %xmm0, %xmm1     # xmm1.low = xmm0.high
    vaddsd  %xmm1, %xmm0, %xmm0       # xmm0.low = total of 4 lanes

    # Scalar loop: handle the tail (n % 4 elements; all of them if n < 4)
.Lscalar:
    cmpq    %rdi, %rcx
    jae     .Lsqrt
    vmovsd  (%rsi,%rcx,8), %xmm1      # load x[i]
    vmulsd  %xmm1, %xmm1, %xmm1       # square it
    vaddsd  %xmm1, %xmm0, %xmm0       # accumulate
    incq    %rcx
    jmp     .Lscalar

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0       # xmm0 = sqrt(sum of squares)
    vzeroupper
    ret
    .size   nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
