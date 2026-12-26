    .text
    .globl axpy
    .type axpy, @function
axpy:
    # rcx = n / 4, r8 = n % 4
    movq    %rdi, %rcx
    shrq    $2, %rcx
    movq    %rdi, %r8
    andq    $3, %r8

    # Replicate a into all four lanes of ymm0.
    # Its low lane remains available as scalar a in xmm0.
    vmovddup    %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0

    testq   %rcx, %rcx
    je      .Ltail_check

    .p2align 4
.Lvector_loop:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%rdx), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx)

    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jne     .Lvector_loop

.Ltail_check:
    testq   %r8, %r8
    je      .Ldone

    .p2align 4
.Ltail_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rdx), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx)

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r8
    jne     .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
