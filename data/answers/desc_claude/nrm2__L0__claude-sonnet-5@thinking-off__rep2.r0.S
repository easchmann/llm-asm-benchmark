.text
.globl nrm2
.type nrm2,@function

nrm2:
    # rdi = n, rsi = x
    xorpd   %xmm0, %xmm0        # accumulator vector (sum, 0)
    vxorpd  %ymm1, %ymm1, %ymm1 # accumulator ymm for AVX path
    xorpd   %xmm2, %xmm2        # extra scalar accumulator (unused top)
    testq   %rdi, %rdi
    jle     .Ldone0

    movq    %rdi, %rcx
    xorq    %rax, %rax          # loop index

    cmpq    $4, %rcx
    jl      .Lscalar_setup

    movq    %rcx, %rdx
    andq    $-4, %rdx           # number of elements processable in groups of 4

.Lavx_loop:
    vmovupd (%rsi,%rax,8), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %rax
    cmpq    %rdx, %rax
    jl      .Lavx_loop

    # horizontal sum of ymm1 into xmm0
    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm0
    haddpd  %xmm0, %xmm0

.Lscalar_setup:
    vzeroupper

.Lscalar_loop:
    cmpq    %rcx, %rax
    jge     .Ldone
    movsd   (%rsi,%rax,8), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm0
    incq    %rax
    jmp     .Lscalar_loop

.Ldone:
    sqrtsd  %xmm0, %xmm0
    ret

.Ldone0:
    xorpd   %xmm0, %xmm0
    sqrtsd  %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
