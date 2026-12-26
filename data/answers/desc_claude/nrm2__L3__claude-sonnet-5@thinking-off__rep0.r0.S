# double nrm2(long n, const double *x)
# Computes sqrt(sum(x[i]^2)) for i in [0, n)
#
# Arguments:
#   rdi = n
#   rsi = x
# Returns:
#   xmm0 = result

.globl nrm2
.type nrm2, @function

nrm2:
    xorpd   %xmm0, %xmm0        # scalar accumulator (used for tail)
    vxorpd  %ymm1, %ymm1, %ymm1 # vector accumulator 0
    vxorpd  %ymm2, %ymm2, %ymm2 # vector accumulator 1

    movq    %rdi, %rcx
    xorq    %rax, %rax          # index

    cmpq    $8, %rcx
    jl      .Ltail_setup

    movq    %rcx, %rdx
    andq    $-8, %rdx            # rdx = n rounded down to multiple of 8

.Lloop8:
    vmovupd (%rsi,%rax,8), %ymm3
    vmovupd 32(%rsi,%rax,8), %ymm4
    vmulpd  %ymm3, %ymm3, %ymm3
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm2, %ymm2
    addq    $8, %rax
    cmpq    %rdx, %rax
    jl      .Lloop8

    vaddpd  %ymm2, %ymm1, %ymm1  # combine two accumulators into ymm1

    # horizontal sum of ymm1 into xmm0
    vextractf128 $1, %ymm1, %xmm5
    vaddpd  %xmm5, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovapd %xmm1, %xmm0

.Ltail_setup:
    # scalar tail loop for remaining elements (rax..rcx-1)
.Ltail:
    cmpq    %rcx, %rax
    jge     .Ldone
    movsd   (%rsi,%rax,8), %xmm6
    mulsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm0
    incq    %rax
    jmp     .Ltail

.Ldone:
    sqrtsd  %xmm0, %xmm0
    vzeroupper
    ret

.size nrm2, .-nrm2
