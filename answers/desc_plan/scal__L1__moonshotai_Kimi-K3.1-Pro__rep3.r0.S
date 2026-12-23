    .text
    .globl scal
    .type scal, @function
scal:
    xorl    %eax, %eax              # i = 0
    movq    %rdi, %rcx
    andq    $-4, %rcx               # n_vec = n rounded down to a multiple of 4

    vunpcklpd  %xmm0, %xmm0, %xmm1   # XMM1 = [a, a]
    vinsertf128 $1, %xmm1, %ymm1, %ymm1  # YMM1 = [a, a, a, a]

.Lvector_loop:
    cmpq    %rcx, %rax
    jae     .Lscalar_tail

    vmovupd (%rsi, %rax, 8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi, %rax, 8)

    addq    $4, %rax
    jmp     .Lvector_loop

.Lscalar_tail:
    cmpq    %rdi, %rax
    jae     .Ldone

    vmovsd  (%rsi, %rax, 8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi, %rax, 8)

    incq    %rax
    jmp     .Lscalar_tail

.Ldone:
    vzeroupper
    ret
    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
