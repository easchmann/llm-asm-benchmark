    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # rdi = n, rsi = x; accumulate four squared values per iteration.
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %ecx, %ecx              # i = 0
    movq    %rdi, %rax
    andq    $-4, %rax               # rax = n rounded down to a multiple of 4

.Lvector_loop:
    cmpq    %rax, %rcx
    jge     .Lreduce

    vmovupd (%rsi, %rcx, 8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rcx
    jmp     .Lvector_loop

.Lreduce:
    # Add the upper two 64-bit lanes to the lower two.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    # Add the remaining high lane to the low lane.
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lscalar_loop:
    cmpq    %rdi, %rcx
    jge     .Lsqrt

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
