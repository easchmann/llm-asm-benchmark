# double nrm2(long n, const double *x)
# Computes sqrt(sum of x[i]*x[i]) for i in [0, n).
# Plan: vector loop over 4 doubles at a time with AVX,
# reduce lanes, scalar loop over the tail, square root.

    .text
    .globl nrm2
    .type  nrm2, @function
nrm2:
    # rdi = n, rsi = x
    movq    %rdi, %rax
    andq    $-4, %rax          # rax = n & -4 (largest multiple of 4 <= n)
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rcx, %rcx         # i = 0

    # ---- vector loop: i < n&-4, 4 elements per iteration ----
.Lvec:
    cmpq    %rax, %rcx
    jge     .Lreduce
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1           # x[i..i+3]^2
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rcx
    jmp     .Lvec

    # ---- reduce the four lanes into the low lane of xmm0 ----
.Lreduce:
    # fold high 128 bits onto low 128 bits
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    # fold lane 1 onto lane 0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # ---- scalar loop: remaining elements i = n&-4 .. n-1 ----
.Ltail:
    cmpq    %rdi, %rcx
    jge     .Ldone
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .Ltail

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret
    .size nrm2, .-nrm2
