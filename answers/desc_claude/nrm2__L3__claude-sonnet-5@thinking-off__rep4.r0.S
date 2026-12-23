# double nrm2(long n, const double *x)
# Computes sqrt(sum of squares of x[0..n-1])
#
# AT&T syntax, x86-64 Linux SysV ABI.

.globl nrm2
.type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    vxorpd  %ymm0, %ymm0, %ymm0      # ymm0: 4 accumulators
    vxorpd  %xmm1, %xmm1, %xmm1      # xmm1: scalar accumulator (tail)

    xorq    %rax, %rax               # index counter

    movq    %rdi, %rcx
    andq    $-4, %rcx                # rcx = n rounded down to multiple of 4

    cmpq    $0, %rcx
    je      .Ltail_setup

.Lvec_loop:
    vmovupd (%rsi,%rax,8), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lvec_loop

.Ltail_setup:
    # horizontal sum of ymm0 into xmm1
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0       # xmm0 = low128 + high128 (2 doubles)
    vhaddpd %xmm0, %xmm0, %xmm0       # xmm0[0] = sum of 2 doubles
    vaddsd  %xmm0, %xmm1, %xmm1       # add into scalar accumulator

.Lscalar_loop:
    cmpq    %rdi, %rax
    jae     .Ldone
    vmovsd  (%rsi,%rax,8), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    incq    %rax
    jmp     .Lscalar_loop

.Ldone:
    vsqrtsd %xmm1, %xmm1, %xmm0
    vzeroupper
    ret

.size nrm2, .-nrm2
