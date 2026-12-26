    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function

.macro SOUND off
    movsd   \off+0(%rax), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   \off+40(%rax), %xmm2
    mulsd   \off+32(%rax), %xmm2
    divsd   %xmm1, %xmm2
    sqrtsd  %xmm2, %xmm2
.endm

spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone
    movsd   .Lhalf(%rip), %xmm5
    movsd   .Ltenth(%rip), %xmm6
    xorpd   %xmm7, %xmm7
    movq    %rsi, %rax
    xorl    %ecx, %ecx
.Lloop:
    # cell i-1
    SOUND 0
    movsd   32(%rax), %xmm3
    movapd  %xmm2, %xmm4
    # cell i
    SOUND 56
    minsd   56+32(%rax), %xmm3
    minsd   %xmm2, %xmm4
    # cell i+1
    SOUND 112
    movsd   112+32(%rax), %xmm8
    minsd   %xmm8, %xmm3
    minsd   %xmm2, %xmm4
    # divv
    movsd   112+8(%rax), %xmm10
    subsd   8(%rax), %xmm10
    mulsd   %xmm5, %xmm10
    # |gradp|
    movapd  %xmm8, %xmm11
    subsd   32(%rax), %xmm11
    mulsd   %xmm5, %xmm11
    movapd  %xmm7, %xmm12
    subsd   %xmm11, %xmm12
    maxsd   %xmm12, %xmm11
    # cond1
    mulsd   %xmm5, %xmm3
    ucomisd %xmm3, %xmm11
    setae   %r8b
    # cond2
    mulsd   %xmm6, %xmm4
    movapd  %xmm7, %xmm13
    subsd   %xmm4, %xmm13
    ucomisd %xmm10, %xmm13
    setae   %r9b
    andb    %r9b, %r8b
    movzbl  %r8b, %r8d
    movq    %r8, (%rdx,%rcx,8)
    incq    %rcx
    addq    $56, %rax
    cmpq    %rdi, %rcx
    jl      .Lloop
.Ldone:
    ret

    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 8
.Lhalf:  .double 0.5
.Ltenth: .double 0.1
    .section .note.GNU-stack,"",@progbits
