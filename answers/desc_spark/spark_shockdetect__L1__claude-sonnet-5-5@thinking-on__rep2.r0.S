    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function
spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone
    movq    %rsi, %r8            # pointer to cell i-1
    xorl    %eax, %eax
.Lloop:
    # c[i-1] -> xmm1
    movsd   40(%r8), %xmm1
    mulsd   32(%r8), %xmm1
    movsd   (%r8), %xmm7
    maxsd   %xmm0, %xmm7
    divsd   %xmm7, %xmm1
    sqrtsd  %xmm1, %xmm1
    # c[i] -> xmm2
    movsd   96(%r8), %xmm2
    mulsd   88(%r8), %xmm2
    movsd   56(%r8), %xmm7
    maxsd   %xmm0, %xmm7
    divsd   %xmm7, %xmm2
    sqrtsd  %xmm2, %xmm2
    # c[i+1] -> xmm3
    movsd   152(%r8), %xmm3
    mulsd   144(%r8), %xmm3
    movsd   112(%r8), %xmm7
    maxsd   %xmm0, %xmm7
    divsd   %xmm7, %xmm7
    movsd   112(%r8), %xmm7
    maxsd   %xmm0, %xmm7
    divsd   %xmm7, %xmm3
    sqrtsd  %xmm3, %xmm3
    minsd   %xmm2, %xmm1
    minsd   %xmm3, %xmm1         # cmin
    mulsd   .Ltenth(%rip), %xmm1
    pxor    %xmm10, %xmm10
    subsd   %xmm1, %xmm10        # -(0.1*cmin)
    # pmin
    movsd   32(%r8), %xmm4
    minsd   88(%r8), %xmm4
    minsd   144(%r8), %xmm4
    mulsd   .Lhalf(%rip), %xmm4
    # grad
    movsd   144(%r8), %xmm8
    subsd   32(%r8), %xmm8
    mulsd   .Lhalf(%rip), %xmm8
    andpd   .Labsmask(%rip), %xmm8
    # div
    movsd   120(%r8), %xmm9
    subsd   8(%r8), %xmm9
    mulsd   .Lhalf(%rip), %xmm9
    xorl    %ecx, %ecx
    xorl    %r9d, %r9d
    ucomisd %xmm4, %xmm8
    setae   %cl
    ucomisd %xmm9, %xmm10
    setae   %r9b
    andl    %r9d, %ecx
    movq    %rcx, (%rdx,%rax,8)
    addq    $56, %r8
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lloop
.Ldone:
    ret
    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.Lhalf:
    .double 0.5
.Ltenth:
    .double 0.1
    .section .note.GNU-stack,"",@progbits
