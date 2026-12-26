    .text
    .globl scal
    .type scal, @function
scal:
    movapd  %xmm0, %xmm1
    unpcklpd %xmm1, %xmm1        # broadcast a to both lanes
    # main loop: 8 doubles per iteration
    cmpq    $8, %rdi
    jl      .Lpair
.Lloop8:
    movupd  (%rsi), %xmm2
    movupd  16(%rsi), %xmm3
    movupd  32(%rsi), %xmm4
    movupd  48(%rsi), %xmm5
    mulpd   %xmm1, %xmm2
    mulpd   %xmm1, %xmm3
    mulpd   %xmm1, %xmm4
    mulpd   %xmm1, %xmm5
    movupd  %xmm2, (%rsi)
    movupd  %xmm3, 16(%rsi)
    movupd  %xmm4, 32(%rsi)
    movupd  %xmm5, 48(%rsi)
    addq    $64, %rsi
    subq    $8, %rdi
    cmpq    $8, %rdi
    jge     .Lloop8
.Lpair:
    cmpq    $2, %rdi
    jl      .Ltail
.Lloop2:
    movupd  (%rsi), %xmm2
    mulpd   %xmm1, %xmm2
    movupd  %xmm2, (%rsi)
    addq    $16, %rsi
    subq    $2, %rdi
    cmpq    $2, %rdi
    jge     .Lloop2
.Ltail:
    testq   %rdi, %rdi
    jz      .Ldone
    movsd   (%rsi), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, (%rsi)
.Ldone:
    ret
    .size scal, .-scal
    .section .note.GNU-stack,"",@progbits
