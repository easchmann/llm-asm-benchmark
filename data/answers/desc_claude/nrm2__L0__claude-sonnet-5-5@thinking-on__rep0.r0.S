    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    xorpd   %xmm2, %xmm2
    xorpd   %xmm3, %xmm3
    jmp     .Lcheck8

    .p2align 4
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
.Lcheck8:
    cmpq    $8, %rdi
    jge     .Lloop8

    addpd   %xmm1, %xmm0
    addpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0
    movapd  %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    jmp     .Lcheck1

.Ltail:
    movsd   (%rsi), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm0
    addq    $8, %rsi
    decq    %rdi
.Lcheck1:
    testq   %rdi, %rdi
    jg      .Ltail

    sqrtsd  %xmm0, %xmm0
    ret
    .size nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
