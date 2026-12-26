    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    movq    %rdi, %rcx
.Lloop4:
    cmpq    $4, %rcx
    jl      .Lreduce
    movupd  (%rsi), %xmm2
    movupd  16(%rsi), %xmm3
    mulpd   %xmm2, %xmm2
    mulpd   %xmm3, %xmm3
    addpd   %xmm2, %xmm0
    addpd   %xmm3, %xmm1
    addq    $32, %rsi
    subq    $4, %rcx
    jmp     .Lloop4
.Lreduce:
    addpd   %xmm1, %xmm0
    movapd  %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1
    addsd   %xmm1, %xmm0
.Ltail:
    testq   %rcx, %rcx
    jz      .Ldone
    movsd   (%rsi), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    addq    $8, %rsi
    decq    %rcx
    jmp     .Ltail
.Ldone:
    sqrtsd  %xmm0, %xmm0
    ret
    .size nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
