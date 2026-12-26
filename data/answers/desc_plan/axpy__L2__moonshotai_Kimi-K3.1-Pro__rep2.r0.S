    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Build YMM0 = {a, a, a, a} using AVX instructions only.
    # XMM0 itself remains unchanged for possible scalar cleanup.
    vmovddup    %xmm0, %xmm1
    vinsertf128 $1, %xmm1, %ymm1, %ymm0

    # RAX = n rounded down to a multiple of four; RCX = element index.
    movq        %rdi, %rax
    andq        $-4, %rax
    xorl        %ecx, %ecx

    testq       %rax, %rax
    je          .Ltail_test

    .p2align 4
.Lvector_loop:
    vmovupd     (%rsi,%rcx,8), %ymm1
    vmovupd     (%rdx,%rcx,8), %ymm2
    vmulpd      %ymm0, %ymm1, %ymm1
    vaddpd      %ymm2, %ymm1, %ymm1
    vmovupd     %ymm1, (%rdx,%rcx,8)

    addq        $4, %rcx
    cmpq        %rax, %rcx
    jb          .Lvector_loop

.Ltail_test:
    cmpq        %rdi, %rcx
    jae         .Ldone

    .p2align 4
.Ltail_loop:
    vmovsd      (%rsi,%rcx,8), %xmm1
    vmulsd      %xmm0, %xmm1, %xmm1
    vmovsd      (%rdx,%rcx,8), %xmm2
    vaddsd      %xmm2, %xmm1, %xmm1
    vmovsd      %xmm1, (%rdx,%rcx,8)

    incq        %rcx
    cmpq        %rdi, %rcx
    jb          .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
