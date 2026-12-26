    .text
    .globl axpy
    .type axpy, @function
axpy:
    # RCX = n rounded down to a multiple of 4; RAX = element index.
    movq    %rdi, %rcx
    andq    $-4, %rcx
    xorl    %eax, %eax

    testq   %rcx, %rcx
    je      .Lscalar_tail

    vbroadcastsd %xmm0, %ymm1

    .p2align 4
.Lvector_loop:
    vmovupd (%rsi,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd (%rdx,%rax,8), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rax,8)

    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lvector_loop

.Lscalar_tail:
    cmpq    %rdi, %rax
    jae     .Ldone

    .p2align 4
.Lscalar_loop:
    vmovsd  (%rsi,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  (%rdx,%rax,8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%rax,8)

    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
