    .text
    .globl scal
    .type scal, @function
scal:
    # rdi = n, xmm0 = a, rsi = x
    movq    %rdi, %rcx

    # Replicate a into both lanes of xmm0.  The low lane remains a
    # for the scalar cleanup loop.
    unpcklpd %xmm0, %xmm0

    cmpq    $4, %rcx
    jb      .Ltail

    .p2align 4
.Lloop4:
    movupd  0(%rsi), %xmm1
    movupd  16(%rsi), %xmm2
    mulpd   %xmm0, %xmm1
    mulpd   %xmm0, %xmm2
    movupd  %xmm1, 0(%rsi)
    movupd  %xmm2, 16(%rsi)

    addq    $32, %rsi
    subq    $4, %rcx
    cmpq    $4, %rcx
    jae     .Lloop4

.Ltail:
    testq   %rcx, %rcx
    je      .Ldone

    .p2align 4
.Lscalar:
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi)

    addq    $8, %rsi
    decq    %rcx
    jne     .Lscalar

.Ldone:
    ret
    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
