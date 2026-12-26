    .text
    .globl axpy
    .type axpy, @function
axpy:
    # v = n rounded down to a multiple of four; i = 0.
    movq    %rdi, %r8
    andq    $-4, %r8
    xorl    %ecx, %ecx

    # Preserve scalar a and construct four vector copies of it.
    vmovapd %xmm0, %xmm3
    vmovddup %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0

    testq   %r8, %r8
    je      .Lremainder

    .p2align 4
.Lvector_loop:
    vmovupd (%rsi, %rcx, 8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%rdx, %rcx, 8), %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx, %rcx, 8)

    addq    $4, %rcx
    cmpq    %r8, %rcx
    jb      .Lvector_loop

.Lremainder:
    cmpq    %rdi, %rcx
    jge     .Ldone

    vmovsd  (%rsi, %rcx, 8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vmovsd  (%rdx, %rcx, 8), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx, %rcx, 8)

    incq    %rcx
    jmp     .Lremainder

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
