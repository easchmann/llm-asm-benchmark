    .text
    .globl axpy
    .type axpy, @function
axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y
    xorq        %rax, %rax
    movq        %rdi, %rcx
    andq        $-8, %rcx
    jz          .Ltail
    vbroadcastsd %xmm0, %ymm0
.Lloop8:
    vmulpd      (%rsi,%rax,8), %ymm0, %ymm1
    vmulpd      32(%rsi,%rax,8), %ymm0, %ymm2
    vaddpd      (%rdx,%rax,8), %ymm1, %ymm1
    vaddpd      32(%rdx,%rax,8), %ymm2, %ymm2
    vmovupd     %ymm1, (%rdx,%rax,8)
    vmovupd     %ymm2, 32(%rdx,%rax,8)
    addq        $8, %rax
    cmpq        %rcx, %rax
    jb          .Lloop8
.Ltail:
    cmpq        %rdi, %rax
    jae         .Ldone
.Lloop1:
    vmulsd      (%rsi,%rax,8), %xmm0, %xmm1
    vaddsd      (%rdx,%rax,8), %xmm1, %xmm1
    vmovsd      %xmm1, (%rdx,%rax,8)
    incq        %rax
    cmpq        %rdi, %rax
    jb          .Lloop1
.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
