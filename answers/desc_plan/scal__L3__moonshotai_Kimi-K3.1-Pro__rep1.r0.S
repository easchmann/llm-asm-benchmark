    .text
    .globl scal
    .type scal, @function
scal:
    # Replicate a across all four lanes of YMM0.
    vbroadcastsd %xmm0, %ymm0

    # q = n / 4, r = n % 4.
    movq    %rdi, %rax
    shrq    $2, %rax
    movq    %rdi, %rcx
    andq    $3, %rcx

    testq   %rax, %rax
    jz      .Ltail

    .p2align 4
.Lvector_loop:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq    $32, %rsi
    decq    %rax
    jnz     .Lvector_loop

.Ltail:
    testq   %rcx, %rcx
    jz      .Ldone

.Lscalar_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
