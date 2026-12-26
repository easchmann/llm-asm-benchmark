    .text
    .globl scal
    .type scal, @function
scal:
    # rdi = n, xmm0 = a, rsi = x
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm1        # ymm1 = a a a a

    movq    %rdi, %rax
    andq    $-16, %rax               # number of elements handled by main loop
    xorq    %rcx, %rcx
    jz      .Ltail_setup

.Lloop16:
    vmulpd  (%rsi,%rcx,8), %ymm1, %ymm2
    vmulpd  32(%rsi,%rcx,8), %ymm1, %ymm3
    vmulpd  64(%rsi,%rcx,8), %ymm1, %ymm4
    vmulpd  96(%rsi,%rcx,8), %ymm1, %ymm5
    vmovupd %ymm2, (%rsi,%rcx,8)
    vmovupd %ymm3, 32(%rsi,%rcx,8)
    vmovupd %ymm4, 64(%rsi,%rcx,8)
    vmovupd %ymm5, 96(%rsi,%rcx,8)
    addq    $16, %rcx
    cmpq    %rax, %rcx
    jb      .Lloop16

.Ltail_setup:
    # handle remaining (n - rcx) elements, groups of 4
    movq    %rdi, %rax
    andq    $-4, %rax
    cmpq    %rax, %rcx
    jae     .Ltail1

.Lloop4:
    vmulpd  (%rsi,%rcx,8), %ymm1, %ymm2
    vmovupd %ymm2, (%rsi,%rcx,8)
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jb      .Lloop4

.Ltail1:
    cmpq    %rdi, %rcx
    jae     .Ldone

.Lloop1:
    vmulsd  (%rsi,%rcx,8), %xmm0, %xmm2
    vmovsd  %xmm2, (%rsi,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lloop1

.Ldone:
    vzeroupper
    ret
    .size scal, .-scal
    .section .note.GNU-stack,"",@progbits
