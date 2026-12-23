    .text
    .globl nrm2
    .type   nrm2, @function
nrm2:
    # rdi = n, rsi = x
    # ymm0 = accumulator, rcx = index i, rax = n & -4 (vector bound)
    vpxor   %xmm0, %xmm0, %xmm0          # clear accumulator
    movq    %rdi, %rax
    andq    $-4, %rax                    # rax = n rounded down to multiple of 4
    xorl    %ecx, %ecx                   # i = 0

.Lvec_loop:
    cmpq    %rax, %rcx
    jae     .Lreduce
    vmovupd (%rsi,%rcx,8), %ymm1         # load x[i..i+3] (unaligned ok)
    vmulpd  %ymm1, %ymm1, %ymm1          # squares
    vaddpd  %ymm1, %ymm0, %ymm0          # accumulate
    addq    $4, %rcx
    jmp     .Lvec_loop

.Lreduce:
    # fold upper 128 bits into lower
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    # fold lane 1 into lane 0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lscalar_loop:
    # scalar tail: i while i < n (n in rdi, untouched)
    cmpq    %rdi, %rcx
    jae     .Ldone
    vmovsd  (%rsi,%rcx,8), %xmm1         # x[i]
    vmulsd  %xmm1, %xmm1, %xmm1          # x[i]^2
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .Lscalar_loop

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0          # sqrt(sum of squares)
    vzeroupper
    ret
    .size   nrm2, .-nrm2
