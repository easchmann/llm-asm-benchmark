    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    xorpd   %xmm2, %xmm2
    xorpd   %xmm3, %xmm3
    movq    %rdi, %rcx
    shrq    $3, %rcx
    jz      .Lpair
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
    decq    %rcx
    jnz     .Lloop8
.Lpair:
    addpd   %xmm1, %xmm0
    addpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0
    movq    %rdi, %rcx
    andq    $7, %rcx
    movq    %rcx, %rdx
    shrq    $1, %rdx
    jz      .Lscalar
.Lloop2:
    movupd  (%rsi), %xmm4
    mulpd   %xmm4, %xmm4
    addpd   %xmm4, %xmm0
    addq    $16, %rsi
    decq    %rdx
    jnz     .Lloop2
.Lscalar:
    andq    $1, %rcx
    jz      .Lreduce
    movsd   (%rsi), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm0
.Lreduce:
    movapd  %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm0
    ret
    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
