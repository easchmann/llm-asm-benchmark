    .text
    .globl nrm2
    .type nrm2, @function

# double nrm2(long n, const double *x)
# rdi = n, rsi = x, result in xmm0
# rcx = element index i, rax = n & ~3 (largest multiple of 4 <= n)
# ymm0 = vector accumulator of squares, ymm1 = scratch
nrm2:
    movq    %rdi, %rax              # rax = n
    andq    $-4, %rax               # rax = n & ~3 (vector element count)
    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator = 0
    xorl    %ecx, %ecx              # i = 0
    cmpq    %rax, %rcx
    jae     .Lreduce                # n < 4: skip vector loop

.Lvec:
    vmovupd (%rsi,%rcx,8), %ymm1    # load x[i..i+3] (unaligned OK)
    vmulpd  %ymm1, %ymm1, %ymm1     # square each lane
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jb      .Lvec

.Lreduce:
    # reduce 4 lanes of ymm0 into low lane of xmm0
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = lanes 2,3
    vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = [a0+a2, a1+a3]
    vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1 = [a1+a3, a1+a3]
    vaddsd  %xmm1, %xmm0, %xmm0     # xmm0 = full sum of squares

    # scalar tail for remaining n % 4 elements
    cmpq    %rdi, %rcx
    jae     .Ldone
.Lscalar:
    vmovsd  (%rsi,%rcx,8), %xmm1    # xmm1 = x[i]
    vmulsd  %xmm1, %xmm1, %xmm1     # xmm1 = x[i]^2
    vaddsd  %xmm1, %xmm0, %xmm0     # accumulate
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lscalar

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0     # sqrt of the sum
    vzeroupper
    ret

    .size nrm2, .-nrm2
