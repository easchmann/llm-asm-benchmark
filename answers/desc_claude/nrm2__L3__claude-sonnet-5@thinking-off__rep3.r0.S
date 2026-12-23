# double nrm2(long n, const double *x)
# Computes sqrt(sum of x[i]^2) using plain accumulation (sum of squares)
# AT&T syntax, x86-64 Linux SysV ABI, SSE2/AVX/AVX2 allowed (no AVX512)

.text
.globl nrm2
.type nrm2,@function

nrm2:
    # rdi = n, rsi = x
    vxorpd %ymm0, %ymm0, %ymm0      # ymm0 = accumulator (4 doubles)
    xorq %rax, %rax                 # rax = index

    movq %rdi, %rcx
    andq $-4, %rcx                  # rcx = n rounded down to multiple of 4

    testq %rcx, %rcx
    je .Ltail_setup

.Lvec_loop:
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %rax
    cmpq %rcx, %rax
    jb .Lvec_loop

.Ltail_setup:
    # Horizontal sum of ymm0 into xmm0 (scalar double)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # xmm0 low = sum of squares so far

.Ltail_loop:
    cmpq %rdi, %rax
    jae .Ldone
    vmovsd (%rsi,%rax,8), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rax
    jmp .Ltail_loop

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

.size nrm2, .-nrm2
