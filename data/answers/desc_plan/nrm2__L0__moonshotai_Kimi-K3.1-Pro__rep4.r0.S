    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    xorq    %rax, %rax              # i = 0
    movq    %rdi, %rcx
    andq    $-4, %rcx               # nv = n rounded down to a multiple of 4
    vxorpd  %ymm0, %ymm0, %ymm0     # four vector accumulators = 0

.Lvector_test:
    cmpq    %rcx, %rax
    jge     .Lreduce
    vmovupd (%rsi, %rax, 8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .Lvector_test

.Lreduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # two partial sums in XMM0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     # scalar sum in low double of XMM0

.Ltail_test:
    cmpq    %rdi, %rax
    jge     .Lsqrt
    vmovsd  (%rsi, %rax, 8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %rax
    jmp     .Ltail_test

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret
    .size nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
