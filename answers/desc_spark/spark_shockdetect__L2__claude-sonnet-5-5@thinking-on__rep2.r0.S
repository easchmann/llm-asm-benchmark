    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function
spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone
    movsd   .Lhalf(%rip), %xmm8
    movsd   .Lmask(%rip), %xmm9
    movsd   .Lm01(%rip), %xmm10
.Lloop:
    # left cell
    movsd   0(%rsi), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   32(%rsi), %xmm2
    movsd   40(%rsi), %xmm3
    mulsd   %xmm2, %xmm3
    divsd   %xmm1, %xmm3
    sqrtsd  %xmm3, %xmm3
    # mid cell
    movsd   56(%rsi), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   88(%rsi), %xmm4
    movsd   96(%rsi), %xmm5
    mulsd   %xmm4, %xmm5
    divsd   %xmm1, %xmm5
    sqrtsd  %xmm5, %xmm5
    # right cell
    movsd   112(%rsi), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   144(%rsi), %xmm6
    movsd   152(%rsi), %xmm7
    mulsd   %xmm6, %xmm7
    divsd   %xmm1, %xmm7
    sqrtsd  %xmm7, %xmm7
    # G = |0.5*(p_r - p_l)|
    movsd   %xmm6, %xmm11
    subsd   %xmm2, %xmm11
    mulsd   %xmm8, %xmm11
    andpd   %xmm9, %xmm11
    # pmin
    minsd   %xmm4, %xmm2
    minsd   %xmm6, %xmm2
    mulsd   %xmm8, %xmm2
    # cmin
    minsd   %xmm5, %xmm3
    minsd   %xmm7, %xmm3
    mulsd   %xmm10, %xmm3       # -0.1*cmin
    # D
    movsd   120(%rsi), %xmm12
    subsd   8(%rsi), %xmm12
    mulsd   %xmm8, %xmm12
    xorl    %eax, %eax
    xorl    %ecx, %ecx
    ucomisd %xmm2, %xmm11       # G >= 0.5 pmin
    setae   %al
    ucomisd %xmm12, %xmm3       # -0.1cmin >= D
    setae   %cl
    andl    %ecx, %eax
    movq    %rax, (%rdx)
    addq    $8, %rdx
    addq    $56, %rsi
    decq    %rdi
    jnz     .Lloop
.Ldone:
    ret
    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 8
.Lhalf: .double 0.5
.Lm01:  .double -0.1
.Lmask: .quad 0x7fffffffffffffff
    .section .note.GNU-stack,"",@progbits
