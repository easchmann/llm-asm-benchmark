    .text
    .globl  spark_shockdetect
    .type   spark_shockdetect, @function
# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
# rdi = n, rsi = q, xmm0 = tiny, rdx = shock
spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone
    movsd   .Lhalf(%rip), %xmm8
    movsd   .Lm01(%rip), %xmm9
    movq    .Labs(%rip), %xmm10
    xorl    %ecx, %ecx

.Lloop:
    # sound speed of cell i-1 (offset 0)
    movsd   0(%rsi), %xmm1
    maxsd   %xmm0, %xmm1            # rho < tiny ? tiny : rho
    movsd   40(%rsi), %xmm2
    mulsd   32(%rsi), %xmm2         # gamma*p
    divsd   %xmm1, %xmm2
    sqrtsd  %xmm2, %xmm2            # c(i-1)

    # sound speed of cell i (offset 56)
    movsd   56(%rsi), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   96(%rsi), %xmm3
    mulsd   88(%rsi), %xmm3
    divsd   %xmm1, %xmm3
    sqrtsd  %xmm3, %xmm3            # c(i)

    # sound speed of cell i+1 (offset 112)
    movsd   112(%rsi), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   152(%rsi), %xmm4
    mulsd   144(%rsi), %xmm4
    divsd   %xmm1, %xmm4
    sqrtsd  %xmm4, %xmm4            # c(i+1)

    minsd   %xmm3, %xmm2
    minsd   %xmm4, %xmm2            # cmin
    mulsd   %xmm9, %xmm2            # -0.1*cmin

    # pressures
    movsd   32(%rsi), %xmm5         # p(i-1)
    movsd   144(%rsi), %xmm6        # p(i+1)
    movapd  %xmm5, %xmm7
    minsd   88(%rsi), %xmm7
    minsd   %xmm6, %xmm7            # pmin
    mulsd   %xmm8, %xmm7            # 0.5*pmin
    subsd   %xmm5, %xmm6            # p(i+1)-p(i-1)
    andpd   %xmm10, %xmm6
    mulsd   %xmm8, %xmm6            # dp

    # velocity
    movsd   120(%rsi), %xmm1
    subsd   8(%rsi), %xmm1
    mulsd   %xmm8, %xmm1            # du

    ucomisd %xmm7, %xmm6            # dp >= 0.5*pmin
    setae   %al
    ucomisd %xmm1, %xmm2            # -0.1*cmin >= du
    setae   %r8b
    andb    %r8b, %al
    movzbl  %al, %eax
    movq    %rax, (%rdx,%rcx,8)

    addq    $56, %rsi
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop
.Ldone:
    ret
    .size   spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align  8
.Lhalf:
    .double 0.5
.Lm01:
    .double -0.1
.Labs:
    .quad   0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
