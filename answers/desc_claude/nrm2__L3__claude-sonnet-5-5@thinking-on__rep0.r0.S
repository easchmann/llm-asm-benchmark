    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    cmpq    $4, %rdi
    jl      .Ltail
.Lloop4:
    movupd  (%rsi), %xmm2
    movupd  16(%rsi), %xmm3
    mulpd   %xmm2, %xmm2
    mulpd   %xmm3, %xmm3
    addpd   %xmm2, %xmm0
    addpd   %xmm3, %xmm1
    addq    $32, %rsi
    subq    $4, %rdi
    cmpq    $4, %rdi
    jge     .Lloop4
.Ltail:
    testq   %rdi, %rdi
    jle     .Ldone
.Lloop1:
    movsd   (%rsi), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    addq    $8, %rsi
    decq    %rdi
    jnz     .Lloop1
.Ldone:
    addpd   %xmm1, %xmm0
    movapd  %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm0
    ret
    .size nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
