    .text
    .globl scal
    .type scal, @function
scal:
    test    %rdi, %rdi
    jle     .Ldone
    movapd  %xmm0, %xmm1
    unpcklpd %xmm1, %xmm1        # broadcast a to both lanes
    cmp     $8, %rdi
    jl      .Ltail2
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
    add     $64, %rsi
    sub     $8, %rdi
    cmp     $8, %rdi
    jge     .Lloop8
.Ltail2:
    cmp     $2, %rdi
    jl      .Ltail1
.Lloop2:
    movupd  (%rsi), %xmm2
    mulpd   %xmm1, %xmm2
    movupd  %xmm2, (%rsi)
    add     $16, %rsi
    sub     $2, %rdi
    cmp     $2, %rdi
    jge     .Lloop2
.Ltail1:
    test    %rdi, %rdi
    jz      .Ldone
    movsd   (%rsi), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, (%rsi)
.Ldone:
    ret
    .size scal, .-scal
    .section .note.GNU-stack,"",@progbits
