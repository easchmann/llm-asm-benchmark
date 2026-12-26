    .text
    .globl axpy
    .type axpy, @function
axpy:
    vbroadcastsd %xmm0, %ymm0
    xorq    %rax, %rax              # i = 0

    movq    %rdi, %rcx
    andq    $-8, %rcx               # rcx = n rounded down to a multiple of 8
    jz      .Lcheck4

.Lloop8:
    vmulpd  (%rsi,%rax,8), %ymm0, %ymm1
    vmulpd  32(%rsi,%rax,8), %ymm0, %ymm2
    vaddpd  (%rdx,%rax,8), %ymm1, %ymm1
    vaddpd  32(%rdx,%rax,8), %ymm2, %ymm2
    vmovupd %ymm1, (%rdx,%rax,8)
    vmovupd %ymm2, 32(%rdx,%rax,8)
    addq    $8, %rax
    cmpq    %rcx, %rax
    jb      .Lloop8

.Lcheck4:
    movq    %rdi, %rcx
    subq    %rax, %rcx
    cmpq    $4, %rcx
    jb      .Ltail
    vmulpd  (%rsi,%rax,8), %ymm0, %ymm1
    vaddpd  (%rdx,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rax,8)
    addq    $4, %rax

.Ltail:
    cmpq    %rdi, %rax
    jae     .Ldone
.Lloop1:
    vmulsd  (%rsi,%rax,8), %xmm0, %xmm1
    vaddsd  (%rdx,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lloop1

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
