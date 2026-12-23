    .text
    .globl scal
    .type scal, @function
scal:
    # rax = n & -4: end index of the four-element vector part.
    movq    %rdi, %rax
    andq    $-4, %rax
    xorl    %ecx, %ecx

    # Broadcast a to all four lanes of ymm0, using AVX instructions.
    vmovddup    %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0

    testq   %rax, %rax
    je      .Ltail_test

    .p2align 4
.Lvector_loop:
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rcx,8)
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jb      .Lvector_loop

.Ltail_test:
    cmpq    %rdi, %rcx
    jae     .Ldone

    .p2align 4
.Ltail_loop:
    vmulsd  (%rsi,%rcx,8), %xmm0, %xmm1
    vmovsd  %xmm1, (%rsi,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
