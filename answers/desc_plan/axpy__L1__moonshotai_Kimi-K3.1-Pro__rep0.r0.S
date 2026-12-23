    .text
    .globl axpy
    .type axpy, @function
axpy:
    # q = n / 4, r = n % 4
    movq    %rdi, %rax
    shrq    $2, %rax
    movq    %rdi, %rcx
    andq    $3, %rcx

    # Broadcast a to all four lanes of %ymm0 using AVX only.
    vmovddup    %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0

    testq   %rax, %rax
    jz      .Ltail

.Lvector_loop:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%rdx), %ymm2
    vaddpd  %ymm2, %ymm1, %ymm2
    vmovupd %ymm2, (%rdx)

    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rax
    jne     .Lvector_loop

.Ltail:
    testq   %rcx, %rcx
    jz      .Ldone

.Lscalar_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%rdx), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm2
    vmovsd  %xmm2, (%rdx)

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jne     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
