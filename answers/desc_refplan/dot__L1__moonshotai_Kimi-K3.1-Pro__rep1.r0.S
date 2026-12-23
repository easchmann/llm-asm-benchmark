    .text
    .globl dot
    .type dot, @function
dot:
    # ymm0 holds four partial sums; rcx is the element index.
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rdi, %rax
    andq    $-4, %rax              # rax = n rounded down to a multiple of 4
    xorl    %ecx, %ecx

.Lvector_test:
    cmpq    %rax, %rcx
    jge     .Lreduce
    vmovupd (%rsi, %rcx, 8), %ymm1
    vmulpd  (%rdx, %rcx, 8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rcx
    jmp     .Lvector_test

.Lreduce:
    # Add the upper two lanes to the lower two, then add those two lanes.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lscalar_test:
    cmpq    %rdi, %rcx
    jge     .Ldone
    vmovsd  (%rsi, %rcx, 8), %xmm1
    vmulsd  (%rdx, %rcx, 8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .Lscalar_test

.Ldone:
    vzeroupper
    ret
    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
