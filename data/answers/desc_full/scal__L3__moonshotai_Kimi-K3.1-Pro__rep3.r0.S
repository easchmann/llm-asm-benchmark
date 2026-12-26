    .text
    .globl scal
    .type scal, @function
scal:
    # rdi = n, xmm0 = a, rsi = x
    movq    %rdi, %rcx
    shrq    $1, %rcx                # number of two-element iterations
    jz      .Ltail

    unpcklpd %xmm0, %xmm0           # xmm0 = { a, a }

    .p2align 4
.Lloop:
    movupd  (%rsi), %xmm1
    mulpd   %xmm0, %xmm1
    movupd  %xmm1, (%rsi)
    addq    $16, %rsi
    decq    %rcx
    jne     .Lloop

.Ltail:
    testq   $1, %rdi
    jz      .Ldone
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi)

.Ldone:
    ret
    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
