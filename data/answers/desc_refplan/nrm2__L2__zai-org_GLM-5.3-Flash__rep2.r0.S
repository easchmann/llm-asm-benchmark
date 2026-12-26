# double nrm2(long n, const double *x)
# Computes sqrt(sum of x[i]^2) for i in [0, n).
# GNU assembler, AT&T syntax, System V x86-64 Linux.

    .text
    .globl nrm2
    .type   nrm2, @function
nrm2:
    # n in %rdi, x in %rsi; result in xmm0
    movq    %rdi, %rax              # rax = n
    andq    $-4, %rax               # rax = n & -4 (largest multiple of 4 <= n)
    vpxor   %ymm0, %ymm0, %ymm0     # vector accumulator of squares = 0
    xorl    %ecx, %ecx              # rcx = i = 0

    testq   %rax, %rax
    jz      .Lscalar                # n < 4: skip vector loop

.Lvec:
    vmovupd (%rsi,%rcx,8), %ymm1    # load x[i..i+3] (unaligned)
    vmulpd  %ymm1, %ymm1, %ymm1     # square the four elements
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate into ymm0
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jb      .Lvec                   # while (i < n & -4)

.Lscalar:
    # Reduce the four lanes of ymm0 into the low lane of xmm0
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = lanes 2,3
    vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = (a0+a2, a1+a3)
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0[0] = a0+a1+a2+a3

    # Scalar tail: while (i < n) acc += x[i]*x[i]
    cmpq    %rdi, %rcx
    jae     .Ldone
.Lscalar_loop:
    vmovsd  (%rsi,%rcx,8), %xmm1    # x[i]
    vmulsd  %xmm1, %xmm1, %xmm1     # x[i]*x[i]
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lscalar_loop

.Ldone:
    vsqrtss %xmm0, %xmm0, %xmm0     # sqrt of the low lane
    vzeroupper
    ret

    .size   nrm2, .-nrm2
