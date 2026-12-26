    .text
    .globl  nrm2
    .type   nrm2, @function

# double nrm2(long n, const double *x)
#   %rdi = n (>= 1)
#   %rsi = x
#   returns sqrt(sum x[i]^2) in %xmm0

nrm2:
    # four vector accumulators, all zero
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3

    # main loop: 16 elements per iteration
    movq    %rdi, %rax
    andq    $-16, %rax              # n rounded down to a multiple of 16
    xorl    %ecx, %ecx              # i = 0
    testq   %rax, %rax
    je      .Lreduce4

.Lloop16:
    vmovupd   0(%rsi,%rcx,8), %ymm4
    vmovupd  32(%rsi,%rcx,8), %ymm5
    vmovupd  64(%rsi,%rcx,8), %ymm6
    vmovupd  96(%rsi,%rcx,8), %ymm7
    vmulpd  %ymm4, %ymm4, %ymm4
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  %ymm7, %ymm7, %ymm7
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    addq    $16, %rcx
    cmpq    %rax, %rcx
    jb      .Lloop16

.Lreduce4:
    # fold the four accumulators into one
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    # remaining whole 4-element vectors
    movq    %rdi, %rax
    andq    $-4, %rax               # n rounded down to a multiple of 4
.Lloop4_check:
    cmpq    %rax, %rcx
    jae     .Lhsum
    vmovupd (%rsi,%rcx,8), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $4, %rcx
    jmp     .Lloop4_check

.Lhsum:
    # horizontal sum of %ymm0 into %xmm0 (low double)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = [lo+hi, ...]
    vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1 low = xmm0 high
    vaddsd  %xmm1, %xmm0, %xmm0

    # scalar tail: n % 4 elements
.Ltail_check:
    cmpq    %rdi, %rcx
    jae     .Lsqrt
.Ltail:
    vmovsd  (%rsi,%rcx,8), %xmm4
    vmulsd  %xmm4, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    addq    $1, %rcx
    cmpq    %rdi, %rcx
    jb      .Ltail

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size   nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
