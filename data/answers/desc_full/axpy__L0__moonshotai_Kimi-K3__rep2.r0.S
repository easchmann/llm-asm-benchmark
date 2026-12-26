    .text
    .globl axpy
    .type axpy, @function
    .p2align 4
axpy:
    testq   %rdi, %rdi
    jle     .Lreturn

    vbroadcastsd %xmm0, %ymm0
    xorq    %rax, %rax

.Lloop4:
    cmpq    $4, %rdi
    jb      .Ltail

    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%rdx,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rax,8)

    addq    $4, %rax
    subq    $4, %rdi
    jmp     .Lloop4

.Ltail:
    testq   %rdi, %rdi
    jz      .Ldone

.Ltail_loop:
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rdx,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rax,8)

    incq    %rax
    decq    %rdi
    jnz     .Ltail_loop

.Ldone:
    vzeroupper

.Lreturn:
    ret
    .size axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
