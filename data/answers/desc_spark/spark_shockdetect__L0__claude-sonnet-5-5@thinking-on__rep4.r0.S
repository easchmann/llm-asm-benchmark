    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function
spark_shockdetect:
    movsd   .Lhalf(%rip), %xmm8
    movsd   .Ltenth(%rip), %xmm9
    movsd   .Labsm(%rip), %xmm7
    movsd   .Lsignm(%rip), %xmm6
    xorl    %eax, %eax
.Lloop:
    movsd   .Lmax(%rip), %xmm1
    movsd   .Lmax(%rip), %xmm2

    movsd   32(%rsi), %xmm3
    minsd   %xmm3, %xmm1
    movsd   40(%rsi), %xmm4
    mulsd   %xmm3, %xmm4
    movsd   0(%rsi), %xmm5
    maxsd   %xmm0, %xmm5
    divsd   %xmm5, %xmm4
    sqrtsd  %xmm4, %xmm4
    minsd   %xmm4, %xmm2

    movsd   88(%rsi), %xmm3
    minsd   %xmm3, %xmm1
    movsd   96(%rsi), %xmm4
    mulsd   %xmm3, %xmm4
    movsd   56(%rsi), %xmm5
    maxsd   %xmm0, %xmm5
    divsd   %xmm5, %xmm4
    sqrtsd  %xmm4, %xmm4
    minsd   %xmm4, %xmm2

    movsd   144(%rsi), %xmm3
    minsd   %xmm3, %xmm1
    movsd   152(%rsi), %xmm4
    mulsd   %xmm3, %xmm4
    movsd   112(%rsi), %xmm5
    maxsd   %xmm0, %xmm5
    divsd   %xmm5, %xmm4
    sqrtsd  %xmm4, %xmm4
    minsd   %xmm4, %xmm2

    # divv
    movsd   120(%rsi), %xmm3
    subsd   8(%rsi), %xmm3
    mulsd   %xmm8, %xmm3
    # gradp
    movsd   144(%rsi), %xmm4
    subsd   32(%rsi), %xmm4
    mulsd   %xmm8, %xmm4
    andpd   %xmm7, %xmm4
    # 0.5*minp
    mulsd   %xmm8, %xmm1
    # -(0.1*minc)
    mulsd   %xmm9, %xmm2
    xorpd   %xmm6, %xmm2

    xorl    %ecx, %ecx
    xorl    %r8d, %r8d
    comisd  %xmm1, %xmm4
    setae   %cl
    comisd  %xmm3, %xmm2
    setae   %r8b
    andl    %r8d, %ecx
    movq    %rcx, (%rdx,%rax,8)

    addq    $56, %rsi
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lloop
    ret
    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 8
.Lhalf:  .double 0.5
.Ltenth: .double 0.1
.Lmax:   .double 1.7976931348623157e308
.Labsm:  .quad 0x7fffffffffffffff
.Lsignm: .quad 0x8000000000000000
    .section .note.GNU-stack,"",@progbits
