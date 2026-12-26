# double nrm2(long n, const double *x)
# rdi = n, rsi = x
# Computes sum of squares via AVX2 (4 doubles/iter), then sqrt.

.globl nrm2
.type nrm2, @function

nrm2:
    vxorpd %ymm0, %ymm0, %ymm0      # ymm0 = accumulator vector (4 x double)
    xor %rax, %rax                  # index = 0

    mov %rdi, %rcx
    and $-4, %rcx                   # rcx = n rounded down to multiple of 4

    test %rcx, %rcx
    je .Ltail_setup

.Lvec_loop:
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $4, %rax
    cmp %rcx, %rax
    jl .Lvec_loop

.Ltail_setup:
    # Horizontal sum of ymm0 into xmm0 (scalar double)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0       # xmm0[0]+xmm1[0], xmm0[1]+xmm1[1]
    vhaddpd %xmm0, %xmm0, %xmm0      # sum both lanes -> xmm0[0]

.Lscalar_loop:
    cmp %rdi, %rax
    jge .Ldone
    vmovsd (%rsi,%rax,8), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc %rax
    jmp .Lscalar_loop

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

.size nrm2, .-nrm2
