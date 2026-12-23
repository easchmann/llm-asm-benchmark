    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function
spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone
    movsd   .LChalf(%rip), %xmm8
    movsd   .LCtenth(%rip), %xmm9
    pcmpeqd %xmm10, %xmm10
    psrlq   $1, %xmm10

    # c of cell at rsi+0 -> xmm1
    movsd   40(%rsi), %xmm1
    mulsd   32(%rsi), %xmm1
    movsd   (%rsi), %xmm11
    maxsd   %xmm0, %xmm11
    divsd   %xmm11, %xmm1
    sqrtsd  %xmm1, %xmm1
    # c of cell at rsi+56 -> xmm2
    movsd   96(%rsi), %xmm2
    mulsd   88(%rsi), %xmm2
    movsd   56(%rsi), %xmm11
    maxsd   %xmm0, %xmm11
    divsd   %xmm11, %xmm2
    sqrtsd  %xmm2, %xmm2

.Lloop:
    # c of cell at rsi+112 -> xmm3
    movsd   152(%rsi), %xmm3
    mulsd   144(%rsi), %xmm3
    movsd   112(%rsi), %xmm11
    maxsd   %xmm0, %xmm11
    divsd   %xmm11, %xmm3
    sqrtsd  %xmm3, %xmm3

    # 0.5*pmin
    movsd   32(%rsi), %xmm4
    minsd   88(%rsi), %xmm4
    minsd   144(%rsi), %xmm4
    mulsd   %xmm8, %xmm4

    # -(0.1*cmin)
    movapd  %xmm1, %xmm5
    minsd   %xmm2, %xmm5
    minsd   %xmm3, %xmm5
    mulsd   %xmm9, %xmm5
    xorpd   %xmm6, %xmm6
    subsd   %xmm5, %xmm6

    # div
    movsd   120(%rsi), %xmm7
    subsd   8(%rsi), %xmm7
    mulsd   %xmm8, %xmm7

    # grad
    movsd   144(%rsi), %xmm13
    subsd   32(%rsi), %xmm13
    mulsd   %xmm8, %xmm13
    andpd   %xmm10, %xmm13

    cmplesd %xmm13, %xmm4      # 0.5*pmin <= grad
    cmplesd %xmm6, %xmm7       # div <= -(0.1*cmin)
    andpd   %xmm7, %xmm4
    movq    %xmm4, %rax
    andl    $1, %eax
    movq    %rax, (%rdx)

    addq    $56, %rsi
    addq    $8, %rdx
    movapd  %xmm2, %xmm1
    movapd  %xmm3, %xmm2
    decq    %rdi
    jnz     .Lloop
.Ldone:
    ret
    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 8
.LChalf:
    .double 0.5
.LCtenth:
    .double 0.1
    .section .note.GNU-stack,"",@progbits
