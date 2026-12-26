.text
.globl axpy
.type axpy, @function
axpy:
    movq    %rdi, %rax              # rax = n rounded down to a multiple of 4
    andq    $-4, %rax
    xorl    %ecx, %ecx              # i = 0
    testq   %rax, %rax
    je      .Ltail_check

    # ymm1 = { a, a, a, a }
    vunpcklpd   %xmm0, %xmm0, %xmm1
    vinsertf128 $1, %xmm1, %ymm1, %ymm1

.Lvector_loop:
    vmovupd (%rsi, %rcx, 8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rdx, %rcx, 8), %ymm2, %ymm2
    vmovupd %ymm2, (%rdx, %rcx, 8)

    addq    $4, %rcx
    cmpq    %rax, %rcx
    jb      .Lvector_loop

.Ltail_check:
    cmpq    %rdi, %rcx
    jge     .Ldone

.Lscalar_loop:
    vmovsd  (%rsi, %rcx, 8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  (%rdx, %rcx, 8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx, %rcx, 8)

    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lscalar_loop

.Ldone:
    vzeroupper
    ret
.size axpy, .-axpy

.section .note.GNU-stack,"",@progbits
