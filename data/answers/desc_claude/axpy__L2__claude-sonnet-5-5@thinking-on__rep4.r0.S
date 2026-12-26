    .text
    .globl axpy
    .type axpy, @function
axpy:
    vbroadcastsd %xmm0, %ymm0
    xorl    %eax, %eax
    leaq    -8(%rdi), %rcx
    testq   %rcx, %rcx
    jl      .Ltail_check
.Lloop8:
    vmulpd  (%rsi,%rax,8), %ymm0, %ymm1
    vmulpd  32(%rsi,%rax,8), %ymm0, %ymm2
    vaddpd  (%rdx,%rax,8), %ymm1, %ymm1
    vaddpd  32(%rdx,%rax,8), %ymm2, %ymm2
    vmovupd %ymm1, (%rdx,%rax,8)
    vmovupd %ymm2, 32(%rdx,%rax,8)
    addq    $8, %rax
    cmpq    %rcx, %rax
    jle     .Lloop8
.Ltail_check:
    cmpq    %rdi, %rax
    jge     .Ldone
.Ltail:
    vmulsd  (%rsi,%rax,8), %xmm0, %xmm1
    vaddsd  (%rdx,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Ltail
.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
