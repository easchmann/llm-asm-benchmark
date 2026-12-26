# double nrm2(long n, const double *x)
# rdi = n, rsi = x
# Computes sqrt(sum of x[i]^2) using straightforward accumulation,
# avoiding overflow/underflow concerns is not required (simple sum of squares).

.globl nrm2
.type nrm2,@function

nrm2:
    xorpd   %xmm0, %xmm0        # scalar accumulator (used for remainder)
    vxorpd  %ymm1, %ymm1, %ymm1 # vector accumulator (4 doubles)

    xorq    %rax, %rax          # index = 0
    movq    %rdi, %rcx
    andq    $-4, %rcx           # rcx = n rounded down to multiple of 4

    testq   %rcx, %rcx
    je      .Ltail_setup

.Lvec_loop:
    vmovupd (%rsi,%rax,8), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lvec_loop

.Ltail_setup:
    # Horizontal sum of ymm1 into xmm0
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovapd %xmm1, %xmm0

.Lscalar_loop:
    cmpq    %rdi, %rax
    jge     .Ldone
    movsd   (%rsi,%rax,8), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm0
    incq    %rax
    jmp     .Lscalar_loop

.Ldone:
    sqrtsd  %xmm0, %xmm0
    vzeroupper
    ret

.size nrm2, .-nrm2
