    .text
    .globl  nrm2
    .type   nrm2, @function

# double nrm2(long n, const double *x)
#   rdi = n, rsi = x
#   returns the Euclidean norm sqrt(sum x[i]^2) in xmm0

nrm2:
    xorl    %ecx, %ecx              # i = 0
    movq    %rdi, %rax
    andq    $-4, %rax               # rax = n rounded down to a multiple of 4

    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator of squares = 0

    # vector loop: process 4 doubles per iteration
.Lvec:
    cmpq    %rax, %rcx
    jge     .Lreduce
    vmovupd (%rsi,%rcx,8), %ymm1    # load x[i..i+3]
    vmulpd  %ymm1, %ymm1, %ymm1     # square each element
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate
    addq    $4, %rcx
    jmp     .Lvec

    # reduce the 4 lanes of ymm0 into the low lane of xmm0
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0     # lane0 += lane2, lane1 += lane3
    vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1 low = lane1
    vaddsd  %xmm1, %xmm0, %xmm0     # lane0 += lane1

    # scalar loop for the tail (and the whole array when n < 4)
.Lscalar:
    cmpq    %rdi, %rcx
    jge     .Lsqrt
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .Lscalar

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0     # result = sqrt(sum of squares)
    vzeroupper
    ret

    .size   nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
