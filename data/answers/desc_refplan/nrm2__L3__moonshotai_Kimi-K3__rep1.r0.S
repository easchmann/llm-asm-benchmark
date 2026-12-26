    .text
    .globl nrm2
    .type nrm2, @function

# double nrm2(long n, const double *x)
#   rdi = n, rsi = x
#   returns sqrt(sum_{i=0}^{n-1} x[i]^2) in xmm0

nrm2:
    movq    %rdi, %rax
    andq    $-4, %rax               # rax = n & -4 : end of vector part
    xorl    %ecx, %ecx              # i = 0
    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator = {0,0,0,0}

    # ---- vector loop: 4 doubles per iteration ----
.Lvec:
    cmpq    %rax, %rcx
    jge     .Lreduce
    vmovupd (%rsi,%rcx,8), %ymm1    # load x[i..i+3]
    vmulpd  %ymm1, %ymm1, %ymm1     # square each lane
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate
    addq    $4, %rcx
    jmp     .Lvec

    # ---- reduce 4 lanes of ymm0 into low lane of xmm0 ----
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = upper 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0     # fold upper onto lower
    vhaddpd %xmm0, %xmm0, %xmm0     # low lane = xmm0[0] + xmm0[1]

    # ---- scalar tail: i while i < n ----
.Lscalar:
    cmpq    %rdi, %rcx
    jge     .Lsqrt
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .Lscalar

    # ---- square root and return ----
.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0     # xmm0[0] = sqrt(xmm0[0])
    vzeroupper
    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
