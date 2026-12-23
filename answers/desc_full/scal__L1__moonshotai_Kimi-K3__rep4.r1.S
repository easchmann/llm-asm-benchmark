    .text
    .globl scal
    .type scal, @function
    .p2align 4
scal:
    testq   %rdi, %rdi
    jle     .Lreturn

    vunpcklpd %xmm0, %xmm0, %xmm4         # xmm4 = [a, a]
    vinsertf128 $0x1, %xmm4, %ymm4, %ymm4 # ymm4 = [a, a, a, a]

    movq    %rdi, %rcx
    andq    $-4, %rcx                     # count rounded down to multiple of 4
    xorl    %eax, %eax                    # i = 0
    testq   %rcx, %rcx
    je      .Ltail

    .p2align 4
.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm4, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rax,8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lloop4

.Ltail:
    cmpq    %rdi, %rax
    jae     .Lupper
.Lloop1:
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm4, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%rax,8)
    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Lloop1

.Lupper:
    vzeroupper
.Lreturn:
    ret
    .size scal, .-scal
    .section .note.GNU-stack,"",@progbits
