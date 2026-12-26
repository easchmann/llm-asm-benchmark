    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Broadcast a while preserving the scalar value in XMM0 for the tail.
    vbroadcastsd %xmm0, %ymm1

    # RCX = 4 * floor(n / 4), RAX = current element index.
    movq    %rdi, %rcx
    andq    $-4, %rcx
    xorl    %eax, %eax

    testq   %rcx, %rcx
    je      .Ltail_test

    .p2align 4
.Lvector_loop:
    vmovupd (%rsi,%rax,8), %ymm2
    vmovupd (%rdx,%rax,8), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rax,8)

    addq    $4, %rax
    cmpq    %rcx, %rax
    jne     .Lvector_loop

.Ltail_test:
    cmpq    %rdi, %rax
    je      .Ldone

    .p2align 4
.Lscalar_loop:
    vmovsd  (%rsi,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  (%rdx,%rax,8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%rax,8)

    incq    %rax
    cmpq    %rdi, %rax
    jne     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
