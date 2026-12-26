    .text
    .globl scal
    .type scal, @function
scal:
    movq    %rdi, %rcx
    unpcklpd %xmm0, %xmm0        # broadcast a into both lanes
    movapd  %xmm0, %xmm1
    cmpq    $8, %rcx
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
    subq    $8, %rcx
    cmpq    $8, %rcx
    jge     .Lloop8
.Lpair:
    cmpq    $2, %rcx
    jl      .Ltail
.Lloop2:
    movupd  (%rsi), %xmm2
    mulpd   %xmm1, %xmm2
    movupd  %xmm2, (%rsi)
    addq    $16, %rsi
    subq    $2, %rcx
    cmpq    $2, %rcx
    jge     .Lloop2
.Ltail:
    testq   %rcx, %rcx
    jz      .Ldone
    movsd   (%rsi), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, (%rsi)
.Ldone:
    ret
    .size scal, .-scal
    .section .note.GNU-stack,"",@progbits
