    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function
spark_shockdetect:
    # rdi = n, rsi = q, xmm0 = tiny, rdx = shock
    testq   %rdi, %rdi
    jle     .Ldone
    movabsq $0x7fffffffffffffff, %rax
    movq    %rax, %xmm5             # abs mask
    movabsq $0x3fe0000000000000, %rax
    movq    %rax, %xmm6             # 0.5
    movabsq $0x3fb999999999999a, %rax
    movq    %rax, %xmm7             # 0.1
    movabsq $0x7fefffffffffffff, %rax
    movq    %rax, %xmm8             # DBL_MAX
    xorl    %ecx, %ecx
.Lloop:
    movapd  %xmm8, %xmm1            # minp
    movapd  %xmm8, %xmm2            # minc

    # cell i-1 at offset 0
    movsd   32(%rsi), %xmm3
    minsd   %xmm3, %xmm1
    mulsd   40(%rsi), %xmm3
    movsd   0(%rsi), %xmm4
    maxsd   %xmm0, %xmm4
    divsd   %xmm4, %xmm3
    sqrtsd  %xmm3, %xmm3
    minsd   %xmm3, %xmm2

    # cell i at offset 56
    movsd   88(%rsi), %xmm3
    minsd   %xmm3, %xmm1
    mulsd   96(%rsi), %xmm3
    movsd   56(%rsi), %xmm4
    maxsd   %xmm0, %xmm4
    divsd   %xmm4, %xmm3
    sqrtsd  %xmm3, %xmm3
    minsd   %xmm3, %xmm2

    # cell i+1 at offset 112
    movsd   144(%rsi), %xmm3
    minsd   %xmm3, %xmm1
    mulsd   152(%rsi), %xmm3
    movsd   112(%rsi), %xmm4
    maxsd   %xmm0, %xmm4
    divsd   %xmm4, %xmm3
    sqrtsd  %xmm3, %xmm3
    minsd   %xmm3, %xmm2

    # divv
    movsd   120(%rsi), %xmm3
    subsd   8(%rsi), %xmm3
    mulsd   %xmm6, %xmm3            # divv
    # gradp
    movsd   144(%rsi), %xmm4
    subsd   32(%rsi), %xmm4
    mulsd   %xmm6, %xmm4
    andpd   %xmm5, %xmm4            # |gradp|

    mulsd   %xmm6, %xmm1            # 0.5*minp
    mulsd   %xmm7, %xmm2            # 0.1*minc
    xorpd   %xmm9, %xmm9
    subsd   %xmm2, %xmm9            # -(0.1*minc)

    xorl    %eax, %eax
    xorl    %r8d, %r8d
    comisd  %xmm1, %xmm4            # gradp >= 0.5*minp
    setae   %al
    comisd  %xmm3, %xmm9            # -(0.1minc) >= divv
    setae   %r8b
    andl    %r8d, %eax
    movq    %rax, (%rdx,%rcx,8)

    addq    $56, %rsi
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop
.Ldone:
    ret
    .size spark_shockdetect, .-spark_shockdetect
    .section .note.GNU-stack,"",@progbits
