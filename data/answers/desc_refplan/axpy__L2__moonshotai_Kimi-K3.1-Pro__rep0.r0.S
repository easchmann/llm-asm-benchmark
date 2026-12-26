    .text
    .globl axpy
    .type axpy, @function
axpy:
    # rax = n rounded down to a multiple of four; rcx = element index.
    movq    %rdi, %rax
    andq    $-4, %rax
    xorl    %ecx, %ecx

    # Broadcast a to all four lanes of ymm0, preserving it in xmm0's low lane.
    vmovddup    %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0

    # Skip the vector loop when fewer than four elements remain.
    testq   %rax, %rax
    je      .Lscalar_test

.Lvector_loop:
    vmovupd (%rsi, %rcx, 8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%rdx, %rcx, 8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx, %rcx, 8)

    addq    $4, %rcx
    cmpq    %rax, %rcx
    jb      .Lvector_loop

.Lscalar_test:
    cmpq    %rdi, %rcx
    jae     .Ldone

.Lscalar_loop:
    vmovsd  (%rsi, %rcx, 8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rdx, %rcx, 8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx, %rcx, 8)

    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
