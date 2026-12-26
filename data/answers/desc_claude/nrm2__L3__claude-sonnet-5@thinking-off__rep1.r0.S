# double nrm2(long n, const double *x)
# Computes sqrt(sum of squares of elements of x)
#
# Arguments (System V AMD64 ABI):
#   rdi = n
#   rsi = x
# Return: xmm0 = result

.globl nrm2
.type nrm2, @function

nrm2:
    xorpd   %xmm0, %xmm0        # scalar accumulator (used for tail)
    vxorpd  %ymm1, %ymm1, %ymm1 # vector accumulator (4 doubles)

    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %rcx
    shrq    $2, %rcx            # number of 4-element chunks
    testq   %rcx, %rcx
    je      .Ltail_setup

.Lvec_loop:
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $32, %rsi
    decq    %rcx
    jnz     .Lvec_loop

.Ltail_setup:
    movq    %rdi, %rcx
    andq    $3, %rcx            # remaining elements (0..3)
    testq   %rcx, %rcx
    je      .Lreduce

.Lscalar_loop:
    movsd   (%rsi), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm0
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lscalar_loop

.Lreduce:
    # sum the 4 doubles in ymm1 into xmm1 low
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    # xmm1 now has 2 doubles: [a+c, b+d]
    haddpd  %xmm1, %xmm1
    addsd   %xmm1, %xmm0

.Ldone:
    sqrtsd  %xmm0, %xmm0
    vzeroupper
    ret

.size nrm2, .-nrm2
