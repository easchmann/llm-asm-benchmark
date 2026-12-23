    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # ymm0 holds four partial sums of squares.
    vxorpd      %ymm0, %ymm0, %ymm0

    # rax = largest multiple of 4 not exceeding n.
    movq        %rdi, %rax
    andq        $-4, %rax
    xorl        %ecx, %ecx              # rcx = element index

    testq       %rax, %rax
    je          .Lreduce

.Lvector_loop:
    vmovupd     (%rsi,%rcx,8), %ymm1
    vmulpd      %ymm1, %ymm1, %ymm1
    vaddpd      %ymm1, %ymm0, %ymm0
    addq        $4, %rcx
    cmpq        %rax, %rcx
    jb          .Lvector_loop

.Lreduce:
    # Add the upper two lanes to the lower two lanes.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd      %xmm1, %xmm0, %xmm0

    # Add the remaining high lane to the low lane.
    vpermilpd   $1, %xmm0, %xmm1
    vaddsd      %xmm1, %xmm0, %xmm0

.Lscalar_test:
    cmpq        %rdi, %rcx
    jae         .Lsqrt

    vmovsd      (%rsi,%rcx,8), %xmm1
    vmulsd      %xmm1, %xmm1, %xmm1
    vaddsd      %xmm1, %xmm0, %xmm0
    incq        %rcx
    jmp         .Lscalar_test

.Lsqrt:
    vsqrtsd     %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
