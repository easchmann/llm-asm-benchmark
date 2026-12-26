# double nrm2(long n, const double *x)
# System V: n in %rdi, x in %rsi, result in %xmm0

    .text
    .globl nrm2
    .type   nrm2, @function
nrm2:
    vpxor   %ymm0, %ymm0, %ymm0         # clear 256-bit accumulator
    movq    %rdi, %rax
    andq    $-4, %rax                   # %rax = n & -4 (largest multiple of 4 <= n)
    xorq    %rcx, %rcx                  # i = 0
    cmpq    %rax, %rcx
    jae     .Lreduce

.Lvec:
    vmovupd (%rsi,%rcx,8), %ymm1        # x[i..i+3], unaligned load
    vmulpd  %ymm1, %ymm1, %ymm1         # squares
    vaddpd  %ymm1, %ymm0, %ymm0         # accumulate
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jb      .Lvec

.Lreduce:
    vextractf128 $1, %ymm0, %xmm1       # upper 128 bits -> %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0         # lanes (0+2) and (1+3)
    movhlps %xmm0, %xmm1                # lane 1 of %xmm0 -> low lane of %xmm1
    addsd   %xmm1, %xmm0                # full 4-lane sum in lane 0

.Lscalar:
    cmpq    %rdi, %rcx                  # while i < n
    jae     .Ldone
    vmovsd  (%rsi,%rcx,8), %xmm1        # x[i]
    vmulsd  %xmm1, %xmm1, %xmm1         # square
    vaddsd  %xmm1, %xmm0, %xmm0         # accumulate
    incq    %rcx
    jmp     .Lscalar

.Ldone:
    sqrtsd  %xmm0, %xmm0                # sqrt of the sum
    vzeroupper
    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
