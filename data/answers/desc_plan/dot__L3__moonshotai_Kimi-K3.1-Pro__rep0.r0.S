    .text
    .globl dot
    .type dot, @function
dot:
    xorl    %eax, %eax              # i = 0
    movq    %rdi, %rcx
    andq    $-4, %rcx               # vector_end = n rounded down to a multiple of 4
    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator = 0

.Lvector_loop:
    cmpq    %rcx, %rax
    jae     .Lreduce

    vmovupd (%rsi, %rax, 8), %ymm1
    vmovupd (%rdx, %rax, 8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rax
    jmp     .Lvector_loop

.Lreduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # add upper and lower 128-bit halves
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     # sum the two remaining doubles

.Lscalar_loop:
    cmpq    %rdi, %rax
    jae     .Ldone

    vmovsd  (%rsi, %rax, 8), %xmm1
    vmovsd  (%rdx, %rax, 8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rax
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
