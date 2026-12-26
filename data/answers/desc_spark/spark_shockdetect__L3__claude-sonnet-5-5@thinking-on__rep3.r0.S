    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function
spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone
    pcmpeqd %xmm9, %xmm9
    psrlq   $1, %xmm9              # abs mask
    movsd   .Lhalf(%rip), %xmm11
    movsd   .Lm01(%rip), %xmm12
.Lloop:
    movsd   0(%rsi), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   40(%rsi), %xmm2
    mulsd   32(%rsi), %xmm2
    divsd   %xmm1, %xmm2
    sqrtsd  %xmm2, %xmm2

    movsd   56(%rsi), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   96(%rsi), %xmm3
    mulsd   88(%rsi), %xmm3
    divsd   %xmm1, %xmm3
    sqrtsd  %xmm3, %xmm3

    movsd   112(%rsi), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   152(%rsi), %xmm4
    mulsd   144(%rsi), %xmm4
    divsd   %xmm1, %xmm4
    sqrtsd  %xmm4, %xmm4

    minsd   %xmm3, %xmm2
    minsd   %xmm4, %xmm2
    mulsd   %xmm12, %xmm2          # -0.1 * cmin

    movsd   32(%rsi), %xmm5
    movsd   88(%rsi), %xmm6
    movsd   144(%rsi), %xmm7
    movapd  %xmm5, %xmm8
    minsd   %xmm6, %xmm8
    minsd   %xmm7, %xmm8           # min pressure
    subsd   %xmm5, %xmm7
    andpd   %xmm9, %xmm7           # |p+ - p-|
    ucomisd %xmm8, %xmm7
    setae   %al

    movsd   120(%rsi), %xmm10
    subsd   8(%rsi), %xmm10
    mulsd   %xmm11, %xmm10         # 0.5*du
    ucomisd %xmm2, %xmm10
    setbe   %cl

    andb    %cl, %al
    movzbl  %al, %eax
    movq    %rax, (%rdx)

    addq    $56, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lloop
.Ldone:
    ret
    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5
.Lm01:
    .double -0.1
    .section .note.GNU-stack,"",@progbits
