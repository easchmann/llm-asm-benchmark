    .text
    .globl scal
    .type scal, @function
scal:
    # n is in %rdi, a in %xmm0, and x in %rsi.
    movq    %rdi, %rax
    cmpq    $4, %rax
    jb      .Ltail

    vbroadcastsd %xmm0, %ymm1

    .p2align 4
.Lvector_loop:
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi)

    addq    $32, %rsi
    subq    $4, %rax
    cmpq    $4, %rax
    jae     .Lvector_loop

    vzeroupper

.Ltail:
    testq   %rax, %rax
    je      .Ldone

.Lscalar_loop:
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi)

    addq    $8, %rsi
    decq    %rax
    jne     .Lscalar_loop

.Ldone:
    ret
    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
