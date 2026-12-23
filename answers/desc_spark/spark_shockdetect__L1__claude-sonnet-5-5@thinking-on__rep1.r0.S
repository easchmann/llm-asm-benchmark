    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function

    .macro CALC off, dst
    movsd   \off+32(%rax), \dst
    mulsd   \off+40(%rax), \dst
    movsd   \off(%rax), %xmm9
    maxsd   %xmm0, %xmm9
    divsd   %xmm9, \dst
    sqrtsd  \dst, \dst
    .endm

spark_shockdetect:
    movq    %rsi, %rax
    movsd   .Lhalf(%rip), %xmm10
    movsd   .Ltenth(%rip), %xmm11
    movq    .Labs(%rip), %xmm12
    CALC    0, %xmm1
    CALC    56, %xmm2
.Lloop:
    CALC    112, %xmm3
    movsd   32(%rax), %xmm4
    minsd   88(%rax), %xmm4
    minsd   144(%rax), %xmm4
    movapd  %xmm1, %xmm5
    minsd   %xmm2, %xmm5
    minsd   %xmm3, %xmm5
    movsd   120(%rax), %xmm6
    subsd   8(%rax), %xmm6
    mulsd   %xmm10, %xmm6
    movsd   144(%rax), %xmm7
    subsd   32(%rax), %xmm7
    mulsd   %xmm10, %xmm7
    andpd   %xmm12, %xmm7
    mulsd   %xmm10, %xmm4
    mulsd   %xmm11, %xmm5
    xorpd   %xmm8, %xmm8
    subsd   %xmm5, %xmm8
    xorl    %ecx, %ecx
    comisd  %xmm4, %xmm7
    setae   %cl
    xorl    %r8d, %r8d
    comisd  %xmm6, %xmm8
    setae   %r8b
    andl    %r8d, %ecx
    movq    %rcx, (%rdx)
    movapd  %xmm2, %xmm1
    movapd  %xmm3, %xmm2
    addq    $56, %rax
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lloop
    ret
    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 8
.Lhalf:  .double 0.5
.Ltenth: .double 0.1
.Labs:   .quad 0x7fffffffffffffff
    .section .note.GNU-stack,"",@progbits
