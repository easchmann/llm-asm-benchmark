    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    xorps   %xmm0, %xmm0
    xorps   %xmm1, %xmm1
    xorps   %xmm2, %xmm2
    xorps   %xmm3, %xmm3
    cmpq    $8, %rdi
    jl      .Lreduce
.Lloop8:
    movupd  (%rsi), %xmm4
    movupd  16(%rsi), %xmm5
    movupd  32(%rsi), %xmm6
    movupd  48(%rsi), %xmm7
    mulpd   %xmm4, %xmm4
    mulpd   %xmm5, %xmm5
    mulpd   %xmm6, %xmm6
    mulpd   %xmm7, %xmm7
    addpd   %xmm4, %xmm0
    addpd   %xmm5, %xmm1
    addpd   %xmm6, %xmm2
    addpd   %xmm7, %xmm3
    addq    $64, %rsi
    subq    $8, %rdi
    cmpq    $8, %rdi
    jge     .Lloop8
.Lreduce:
    addpd   %xmm1, %xmm0
    addpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0
    movapd  %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    testq   %rdi, %rdi
    jz      .Ldone
.Ltail:
    movsd   (%rsi), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm0
    addq    $8, %rsi
    decq    %rdi
    jnz     .Ltail
.Ldone:
    sqrtsd  %xmm0, %xmm0
    ret
    .size nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
