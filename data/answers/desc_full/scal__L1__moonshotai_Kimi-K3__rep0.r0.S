    .text
    .p2align 4
    .globl scal
    .type scal, @function
scal:
    testq   %rdi, %rdi
    jle     .Lret

    vmovddup %xmm0, %xmm1
    vinsertf128 $1, %xmm1, %ymm1, %ymm1

    movq    %rdi, %rcx
    andq    $-4, %rcx
    xorl    %eax, %eax
    testq   %rcx, %rcx
    je      .Ltail

    .p2align 4
.Lvec4:
    vmovupd (%rsi,%rax,8), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%rax,8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lvec4

.Ltail:
    cmpq    %rdi, %rax
    jae     .Ldone

    .p2align 4
.Lone:
    vmovsd  (%rsi,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%rax,8)
    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Lone

.Ldone:
    vzeroupper
.Lret:
    ret
    .size scal, .-scal
    .section .note.GNU-stack,"",@progbits
