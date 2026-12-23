    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function

.macro CALC off, dst
    movsd   \off(%rsi), %xmm11
    maxsd   %xmm0, %xmm11
    movsd   \off+40(%rsi), %xmm12
    mulsd   \off+32(%rsi), %xmm12
    divsd   %xmm11, %xmm12
    sqrtsd  %xmm12, \dst
.endm

spark_shockdetect:
    movsd   .Lhalf(%rip), %xmm8
    movsd   .Lneg01(%rip), %xmm9
    movsd   .Labs(%rip), %xmm10
    xorl    %r8d, %r8d
    CALC    0, %xmm1
    CALC    56, %xmm2
.Lloop:
    CALC    112, %xmm3
    # pmin
    movsd   32(%rsi), %xmm4
    minsd   88(%rsi), %xmm4
    minsd   144(%rsi), %xmm4
    mulsd   %xmm8, %xmm4
    # grad
    movsd   144(%rsi), %xmm5
    subsd   32(%rsi), %xmm5
    mulsd   %xmm8, %xmm5
    andpd   %xmm10, %xmm5
    # cmin
    movapd  %xmm1, %xmm6
    minsd   %xmm2, %xmm6
    minsd   %xmm3, %xmm6
    mulsd   %xmm9, %xmm6
    # div
    movsd   120(%rsi), %xmm7
    subsd   8(%rsi), %xmm7
    mulsd   %xmm8, %xmm7
    ucomisd %xmm4, %xmm5
    setae   %al
    ucomisd %xmm7, %xmm6
    setae   %cl
    andb    %cl, %al
    movzbl  %al, %eax
    movq    %rax, (%rdx,%r8,8)
    movapd  %xmm2, %xmm1
    movapd  %xmm3, %xmm2
    addq    $56, %rsi
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lloop
    ret

    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 16
.Labs:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.Lhalf:
    .double 0.5
.Lneg01:
    .double -0.1
    .section .note.GNU-stack,"",@progbits
