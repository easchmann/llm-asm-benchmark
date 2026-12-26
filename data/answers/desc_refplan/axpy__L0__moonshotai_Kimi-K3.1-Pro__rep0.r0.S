    .text
    .globl axpy
    .type axpy, @function
axpy:
    xorl    %ecx, %ecx              # i = 0
    movq    %rdi, %rax
    andq    $-4, %rax               # rax = n rounded down to a multiple of 4
    vbroadcastsd %xmm0, %ymm0       # all four lanes contain a

    testq   %rax, %rax
    je      .Lscalar_test

    .p2align 4
.Lvector_loop:
    vmulpd  (%rsi,%rcx,8), %ymm0, %ymm1
    vaddpd  (%rdx,%rcx,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rcx,8)

    addq    $4, %rcx
    cmpq    %rax, %rcx
    jb      .Lvector_loop

.Lscalar_test:
    cmpq    %rdi, %rcx
    jge     .Ldone

    .p2align 4
.Lscalar_loop:
    vmulsd  (%rsi,%rcx,8), %xmm0, %xmm1
    vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rcx,8)

    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
