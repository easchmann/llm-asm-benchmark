# double nrm2(long n, const double *x)
# Computes Euclidean norm sqrt(sum x[i]^2)
# rdi = n, rsi = x

.globl nrm2
.text
nrm2:
    xorpd   %xmm0, %xmm0        # scalar accumulator (fallback / tail)
    vxorpd  %ymm1, %ymm1, %ymm1 # vector accumulator (4 doubles)
    xorq    %rcx, %rcx          # index i = 0

    movq    %rdi, %rax
    cmpq    $4, %rax
    jl      .Ltail_loop

    movq    %rax, %rdx
    andq    $-4, %rdx           # rdx = n rounded down to multiple of 4

.Lvec_loop:
    cmpq    %rdx, %rcx
    jge     .Lvec_done
    vmovupd (%rsi,%rcx,8), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %rcx
    jmp     .Lvec_loop

.Lvec_done:
    # horizontal sum of ymm1 into xmm0
    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm1   # xmm1 = low128 + high128 (2 doubles)
    vhaddpd %xmm1, %xmm1, %xmm1   # xmm1[0] = sum of both
    vmovsd  %xmm1, %xmm0, %xmm0
    movapd  %xmm1, %xmm0

.Ltail_loop:
    cmpq    %rax, %rcx
    jge     .Ldone
    movsd   (%rsi,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    incq    %rcx
    jmp     .Ltail_loop

.Ldone:
    sqrtsd  %xmm0, %xmm0
    vzeroupper
    ret
