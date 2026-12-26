    .text
    .globl dot
    .type dot, @function
dot:
    # ymm0 holds four independent partial sums.
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %ecx, %ecx              # i = 0

    movq    %rdi, %rax
    andq    $-4, %rax               # rax = n rounded down to a multiple of 4

    cmpq    %rax, %rcx
    jge     .Lreduce

.Lvector_loop:
    vmovupd (%rsi, %rcx, 8), %ymm1
    vmulpd  (%rdx, %rcx, 8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Lvector_loop

.Lreduce:
    # Add the upper two lanes to the lower two lanes.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    # Add the high scalar lane to the low scalar lane.
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Handle the remaining n % 4 elements.
    cmpq    %rdi, %rcx
    jge     .Ldone

.Lscalar_loop:
    vmovsd  (%rsi, %rcx, 8), %xmm1
    vmulsd  (%rdx, %rcx, 8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size dot, .-dot
    .section .note.GNU-stack,"",@progbits
