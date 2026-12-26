    .text
    .globl ni_flattening
    .type ni_flattening, @function
ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone
    addq    $112, %rsi
    xorl    %ecx, %ecx
    movsd   .Lone(%rip), %xmm8
    movapd  .Labs(%rip), %xmm9
.Lloop:
    movsd   88(%rsi), %xmm0
    subsd   -24(%rsi), %xmm0
    andpd   %xmm9, %xmm0
    movsd   144(%rsi), %xmm1
    subsd   -80(%rsi), %xmm1
    andpd   %xmm9, %xmm1
    movsd   .Leps(%rip), %xmm2
    maxsd   %xmm2, %xmm1
    movapd  %xmm0, %xmm3
    divsd   %xmm1, %xmm3
    movsd   .L085(%rip), %xmm4
    subsd   %xmm3, %xmm4
    divsd   .L010(%rip), %xmm4
    minsd   %xmm8, %xmm4
    xorpd   %xmm2, %xmm2
    maxsd   %xmm2, %xmm4
    movapd  %xmm8, %xmm5
    movsd   64(%rsi), %xmm6
    comisd  8(%rsi), %xmm6
    jae     .Lskip
    movsd   40(%rsi), %xmm7
    mulsd   32(%rsi), %xmm7
    divsd   %xmm7, %xmm0
    movsd   .L075(%rip), %xmm7
    subsd   %xmm0, %xmm7
    divsd   .L050(%rip), %xmm7
    minsd   %xmm8, %xmm7
    maxsd   %xmm7, %xmm4
    movapd  %xmm4, %xmm5
.Lskip:
    minsd   %xmm8, %xmm5
    movsd   %xmm5, (%rdx,%rcx,8)
    addq    $56, %rsi
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop
.Ldone:
    ret
    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 16
.Labs:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
.Lone:  .double 1.0
.Leps:  .double 1e-99
.L085:  .double 0.85
.L010:  .double 0.10
.L075:  .double 0.75
.L050:  .double 0.50
    .section .note.GNU-stack,"",@progbits
