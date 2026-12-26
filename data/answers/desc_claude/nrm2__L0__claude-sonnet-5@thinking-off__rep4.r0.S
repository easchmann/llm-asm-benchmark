# double nrm2(long n, const double *x)
# rdi = n, rsi = x
# returns sqrt(sum(x[i]*x[i])) in xmm0

.globl nrm2
.type nrm2,@function

nrm2:
    xorpd   %xmm0, %xmm0        # scalar accumulator
    vxorpd  %ymm1, %ymm1, %ymm1 # vector accumulator (4 doubles)
    xorq    %rax, %rax          # index i = 0

    movq    %rdi, %rcx
    andq    $-4, %rcx           # rcx = n rounded down to multiple of 4

    cmpq    $4, %rcx
    jb      .Ltail_setup

.Lvec_loop:
    vmovupd (%rsi,%rax,8), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lvec_loop

.Ltail_setup:
    # horizontal sum of ymm1 into xmm0
    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovapd %xmm1, %xmm0

.Lscalar_loop:
    cmpq    %rdi, %rax
    jge     .Ldone
    vmovsd  (%rsi,%rax,8), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %rax
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    sqrtsd  %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
