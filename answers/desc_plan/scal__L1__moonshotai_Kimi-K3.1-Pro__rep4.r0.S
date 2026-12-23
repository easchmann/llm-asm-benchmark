    .text
    .globl scal
    .type scal, @function
scal:
    # q = n / 4, r = n % 4
    movq    %rdi, %rcx
    movq    %rdi, %rdx
    shrq    $2, %rcx
    andq    $3, %rdx

    # Preserve a in xmm0 and broadcast it for vector multiplication.
    vbroadcastsd %xmm0, %ymm1

    testq   %rcx, %rcx
    jz      .Ltail_check

    .p2align 4
.Lvector_loop:
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi)
    addq    $32, %rsi
    decq    %rcx
    jnz     .Lvector_loop

.Ltail_check:
    testq   %rdx, %rdx
    jz      .Ldone

.Ltail_loop:
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi)
    addq    $8, %rsi
    decq    %rdx
    jnz     .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
