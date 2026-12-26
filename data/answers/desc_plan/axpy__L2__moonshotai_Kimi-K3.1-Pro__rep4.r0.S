    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Q = n / 4, R = n % 4
    movq    %rdi, %rcx
    shrq    $2, %rcx
    movq    %rdi, %r8
    andq    $3, %r8

    # Broadcast a to all four double-precision lanes.
    vbroadcastsd %xmm0, %ymm0

    testq   %rcx, %rcx
    je      .Ltail_check

    .p2align 4
.Lvector_loop:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%rdx), %ymm2
    vaddpd  %ymm2, %ymm1, %ymm2
    vmovupd %ymm2, (%rdx)

    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jne     .Lvector_loop

.Ltail_check:
    testq   %r8, %r8
    je      .Ldone

    .p2align 4
.Lscalar_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%rdx), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx)

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r8
    jne     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
