    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function
# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
# rdi = n, rsi = q, xmm0 = tiny, rdx = shock
spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone
    movsd   .Lhalf(%rip), %xmm13
    movsd   .Lm01(%rip), %xmm14
    movapd  .Labsmask(%rip), %xmm15
    xorl    %ecx, %ecx
.Lloop:
    # pressures
    movsd   32(%rsi), %xmm1         # p(i-1)
    movsd   88(%rsi), %xmm2         # p(i)
    movsd   144(%rsi), %xmm3        # p(i+1)
    movapd  %xmm3, %xmm4
    subsd   %xmm1, %xmm4            # dp
    andpd   %xmm15, %xmm4
    mulsd   %xmm13, %xmm4           # 0.5*|dp|
    minsd   %xmm2, %xmm1
    minsd   %xmm3, %xmm1            # pmin
    mulsd   %xmm13, %xmm1           # 0.5*pmin
    xorl    %eax, %eax
    ucomisd %xmm1, %xmm4            # 0.5|dp| >= 0.5 pmin ?
    setae   %al

    # sound speeds
    # cell i-1
    movsd   0(%rsi), %xmm5
    maxsd   %xmm0, %xmm5
    movsd   40(%rsi), %xmm6
    mulsd   32(%rsi), %xmm6
    divsd   %xmm5, %xmm6
    sqrtsd  %xmm6, %xmm6
    # cell i
    movsd   56(%rsi), %xmm5
    maxsd   %xmm0, %xmm5
    movsd   96(%rsi), %xmm7
    mulsd   88(%rsi), %xmm7
    divsd   %xmm5, %xmm7
    sqrtsd  %xmm7, %xmm7
    # cell i+1
    movsd   112(%rsi), %xmm5
    maxsd   %xmm0, %xmm5
    movsd   152(%rsi), %xmm8
    mulsd   144(%rsi), %xmm8
    divsd   %xmm5, %xmm8
    sqrtsd  %xmm8, %xmm8
    minsd   %xmm7, %xmm6
    minsd   %xmm8, %xmm6            # cmin
    mulsd   %xmm14, %xmm6           # -0.1*cmin

    movsd   120(%rsi), %xmm9        # u(i+1)
    subsd   8(%rsi), %xmm9          # du
    mulsd   %xmm13, %xmm9           # 0.5*du
    xorl    %r8d, %r8d
    ucomisd %xmm9, %xmm6            # -0.1 cmin >= 0.5 du ?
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

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lhalf:
    .double 0.5
.Lm01:
    .double -0.1
    .section .note.GNU-stack,"",@progbits
