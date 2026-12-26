    .text
    .globl axpy
    .type axpy, @function
axpy:
    vbroadcastsd %xmm0, %ymm1
    xorl    %eax, %eax
    leaq    -8(%rdi), %rcx
.L8:
    cmpq    %rcx, %rax
    jg      .L4
    vmulpd  (%rsi,%rax,8), %ymm1, %ymm2
    vmulpd  32(%rsi,%rax,8), %ymm1, %ymm3
    vaddpd  (%rdx,%rax,8), %ymm2, %ymm2
    vaddpd  32(%rdx,%rax,8), %ymm3, %ymm3
    vmovupd %ymm2, (%rdx,%rax,8)
    vmovupd %ymm3, 32(%rdx,%rax,8)
    addq    $8, %rax
    jmp     .L8
.L4:
    leaq    4(%rax), %r8
    cmpq    %rdi, %r8
    jg      .Ltail
    vmulpd  (%rsi,%rax,8), %ymm1, %ymm2
    vaddpd  (%rdx,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rax,8)
    addq    $4, %rax
.Ltail:
    cmpq    %rdi, %rax
    jge     .Ldone
    vmovsd  (%rsi,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  (%rdx,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%rax,8)
    incq    %rax
    jmp     .Ltail
.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
