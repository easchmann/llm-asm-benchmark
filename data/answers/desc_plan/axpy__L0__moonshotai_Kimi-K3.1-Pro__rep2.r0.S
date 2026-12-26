    .text
    .globl axpy
    .type axpy, @function
axpy:
    xorl    %eax, %eax              # i = 0
    movq    %rdi, %rcx
    andq    $-4, %rcx               # vector_limit = n & ~3
    vbroadcastsd %xmm0, %ymm0       # four copies of a

    cmpq    %rcx, %rax
    jge     .Ltail

.Lvector_loop:
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rax,8)

    addq    $4, %rax
    cmpq    %rcx, %rax
    jl      .Lvector_loop

.Ltail:
    cmpq    %rdi, %rax
    jge     .Ldone

.Lscalar_loop:
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%rdx,%rax,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%rax,8)

    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
