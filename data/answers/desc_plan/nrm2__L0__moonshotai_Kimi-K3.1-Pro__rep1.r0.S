    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # RDI = n, RSI = x
    vxorpd  %ymm0, %ymm0, %ymm0       # four-lane accumulator
    xorl    %eax, %eax                # i = 0

    movq    %rdi, %rcx
    andq    $-4, %rcx                 # n4 = n rounded down to a multiple of 4
    testq   %rcx, %rcx
    je      .Lreduce

    .p2align 4
.Lvector_loop:
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lvector_loop

.Lreduce:
    # Combine the upper and lower 128-bit halves.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    # Add the remaining high double to the low double.
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Handle the remaining zero to three elements.
    cmpq    %rdi, %rax
    jae     .Lsqrt

    .p2align 4
.Ltail_loop:
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Ltail_loop

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
