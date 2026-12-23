    .text
    .globl dot
    .type dot, @function
dot:
    xorl    %eax, %eax              # i = 0
    movq    %rdi, %rcx
    andq    $-4, %rcx               # L = n & ~3
    vxorpd  %ymm0, %ymm0, %ymm0     # four partial sums = 0

    cmpq    %rcx, %rax
    jge     .Lreduce

    .p2align 4
.Lvector_loop:
    vmovupd (%rsi, %rax, 8), %ymm1
    vmovupd (%rdx, %rax, 8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %rcx, %rax
    jl      .Lvector_loop

.Lreduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    cmpq    %rdi, %rax
    jge     .Ldone

    .p2align 4
.Lscalar_loop:
    vmovsd  (%rsi, %rax, 8), %xmm1
    vmulsd  (%rdx, %rax, 8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
