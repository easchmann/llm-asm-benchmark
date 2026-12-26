    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    vxorpd  %ymm0, %ymm0, %ymm0

    movq    %rdi, %rax
    andq    $-4, %rax
    xorl    %ecx, %ecx

    .p2align 4
.Lvector_loop:
    cmpq    %rax, %rcx
    jae     .Lreduce
    vmovupd (%rsi, %rcx, 8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rcx
    jmp     .Lvector_loop

.Lreduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    .p2align 4
.Lscalar_loop:
    cmpq    %rdi, %rcx
    jae     .Lsqrt
    vmovsd  (%rsi, %rcx, 8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .Lscalar_loop

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
