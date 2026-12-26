    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    xorl    %ecx, %ecx                  # i = 0
    vxorpd  %ymm0, %ymm0, %ymm0         # four-lane accumulator = 0

    movq    %rdi, %rax
    andq    $-4, %rax                   # rax = n & -4

    cmpq    %rax, %rcx
    jge     .Lreduce

    .p2align 4
.Lvector_loop:
    vmovupd (%rsi, %rcx, 8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Lvector_loop

.Lreduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0         # lanes: 0+2, 1+3
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0         # scalar sum in low lane

    cmpq    %rdi, %rcx
    jge     .Lsqrt

    .p2align 4
.Lscalar_loop:
    vmovsd  (%rsi, %rcx, 8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lscalar_loop

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret
    .size nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
