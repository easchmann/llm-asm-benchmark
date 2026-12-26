    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Broadcast a to all four lanes of ymm1; xmm0 retains scalar a.
    vunpcklpd   %xmm0, %xmm0, %xmm1
    vinsertf128 $1, %xmm1, %ymm1, %ymm1

    xorl        %eax, %eax              # element index
    movq        %rdi, %rcx
    andq        $-4, %rcx               # n rounded down to a multiple of 4
    je          .Ltail_test

    .p2align 4
.Lvector_loop:
    vmovupd     (%rsi,%rax,8), %ymm2
    vmulpd      %ymm1, %ymm2, %ymm2
    vmovupd     (%rdx,%rax,8), %ymm3
    vaddpd      %ymm3, %ymm2, %ymm2
    vmovupd     %ymm2, (%rdx,%rax,8)

    addq        $4, %rax
    cmpq        %rcx, %rax
    jb          .Lvector_loop

.Ltail_test:
    cmpq        %rdi, %rax
    jae         .Ldone

.Lscalar_loop:
    vmovsd      (%rsi,%rax,8), %xmm2
    vmulsd      %xmm0, %xmm2, %xmm2
    vaddsd      (%rdx,%rax,8), %xmm2, %xmm2
    vmovsd      %xmm2, (%rdx,%rax,8)

    incq        %rax
    cmpq        %rdi, %rax
    jb          .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
