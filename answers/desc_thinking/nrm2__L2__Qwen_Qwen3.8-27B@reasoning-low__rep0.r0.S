    .globl nrm2
    .type nrm2, @function

nrm2:
    xorps   %xmm0, %xmm0
    xorps   %xmm1, %xmm1
    xorps   %xmm2, %xmm2
    xorps   %xmm3, %xmm3

    # main loop iterations = n / 4
    movq    %rdi, %r8
    shrq    $2, %r8

    # tail count = n mod 4
    movq    %rdi, %r9
    andq    $3, %r9

    # Process tail elements (before the main loop)
    testq   %r9, %r9
    jz      .Lmain

    movsd   (%rsi), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm0
    addq    $8, %rsi
    decq    %r9
    je      .Lmain

    movsd   (%rsi), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm1
    addq    $8, %rsi
    decq    %r9
    je      .Lmain

    movsd   (%rsi), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm2
    addq    $8, %rsi
    decq    %r9
    je      .Lmain

.Lmain:
    testq   %r8, %r8
    je      .Ldone

.Lloop:
    movsd   (%rsi), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm0

    movsd   8(%rsi), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm1

    movsd   16(%rsi), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm2

    movsd   24(%rsi), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm3

    addq    $32, %rsi
    decq    %r8
    jnz     .Lloop

.Ldone:
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    sqrtsd  %xmm0, %xmm0
    ret

    .size nrm2, .-nrm2
