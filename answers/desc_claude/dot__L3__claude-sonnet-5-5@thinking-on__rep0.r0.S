    .text
    .globl dot
    .type dot, @function
dot:
    # rdi = n, rsi = x, rdx = y
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    xorpd   %xmm2, %xmm2
    xorpd   %xmm3, %xmm3
    cmpq    $8, %rdi
    jl      .Ltail_check
.Lloop8:
    movupd  (%rsi), %xmm4
    movupd  16(%rsi), %xmm5
    movupd  32(%rsi), %xmm6
    movupd  48(%rsi), %xmm7
    movupd  (%rdx), %xmm8
    movupd  16(%rdx), %xmm9
    movupd  32(%rdx), %xmm10
    movupd  48(%rdx), %xmm11
    mulpd   %xmm8, %xmm4
    mulpd   %xmm9, %xmm5
    mulpd   %xmm10, %xmm6
    mulpd   %xmm11, %xmm7
    addpd   %xmm4, %xmm0
    addpd   %xmm5, %xmm1
    addpd   %xmm6, %xmm2
    addpd   %xmm7, %xmm3
    addq    $64, %rsi
    addq    $64, %rdx
    subq    $8, %rdi
    cmpq    $8, %rdi
    jge     .Lloop8
.Ltail_check:
    addpd   %xmm1, %xmm0
    addpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0
    movapd  %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    testq   %rdi, %rdi
    jle     .Ldone
.Ltail:
    movsd   (%rsi), %xmm4
    mulsd   (%rdx), %xmm4
    addsd   %xmm4, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Ltail
.Ldone:
    ret
    .size dot, .-dot
    .section .note.GNU-stack,"",@progbits
