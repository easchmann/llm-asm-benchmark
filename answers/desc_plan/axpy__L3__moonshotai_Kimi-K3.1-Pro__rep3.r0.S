    .text
    .globl axpy
    .type axpy, @function
    .p2align 4
axpy:
    # RCX = n / 4, R8 = n % 4
    movq    %rdi, %rcx
    shrq    $2, %rcx
    movq    %rdi, %r8
    andq    $3, %r8

    # Broadcast the scalar multiplier into all four lanes.
    vbroadcastsd %xmm0, %ymm1

    testq   %rcx, %rcx
    jz      .Lcheck_remainder

    .p2align 4
.Lvector_loop:
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd (%rdx), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx)

    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lvector_loop

.Lcheck_remainder:
    testq   %r8, %r8
    jz      .Ldone

    .p2align 4
.Lscalar_loop:
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  (%rdx), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx)

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r8
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
