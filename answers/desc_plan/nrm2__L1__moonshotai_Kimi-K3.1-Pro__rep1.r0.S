    .text
    .globl nrm2
    .type nrm2, @function
    .p2align 4
nrm2:
    # ymm0 holds four partial sums; rax is the current element index.
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax

    # rcx = n rounded down to a multiple of four.
    movq    %rdi, %rcx
    andq    $-4, %rcx

.Lvector_test:
    cmpq    %rcx, %rax
    jae     .Lreduce

    vmovupd (%rsi, %rax, 8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rax
    jmp     .Lvector_test

.Lreduce:
    # Add the upper two vector lanes to the lower two.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    # Add the remaining high double to the low double.
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lscalar_test:
    cmpq    %rdi, %rax
    jae     .Lfinish

    vmovsd  (%rsi, %rax, 8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rax
    jmp     .Lscalar_test

.Lfinish:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
