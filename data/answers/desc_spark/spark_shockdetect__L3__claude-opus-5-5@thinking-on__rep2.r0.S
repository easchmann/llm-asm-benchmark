# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
# rdi = n, rsi = q, xmm0 = tiny, rdx = shock

    .section .rodata
    .p2align 4
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.Lhalf:
    .double 0.5
.Lm01:
    .double -0.1

    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function
spark_shockdetect:
    leaq    56(%rsi), %rax              # pointer to cell 0
    xorl    %ecx, %ecx
    movsd   .Lhalf(%rip), %xmm8
    movsd   .Lm01(%rip), %xmm9
    movapd  .Labsmask(%rip), %xmm10
    testq   %rdi, %rdi
    jle     .Ldone

.Lloop:
    # pressures
    movsd   -24(%rax), %xmm1            # p(i-1)
    movsd   32(%rax), %xmm2             # p(i)
    movsd   88(%rax), %xmm3             # p(i+1)

    # dp = 0.5*|p(i+1)-p(i-1)|
    movapd  %xmm3, %xmm4
    subsd   %xmm1, %xmm4
    andpd   %xmm10, %xmm4
    mulsd   %xmm8, %xmm4

    # pthr = 0.5*min(p)
    movapd  %xmm1, %xmm5
    minsd   %xmm2, %xmm5
    minsd   %xmm3, %xmm5
    mulsd   %xmm8, %xmm5

    # c^2 for cell i-1
    movsd   -16(%rax), %xmm6
    mulsd   %xmm1, %xmm6
    movsd   -56(%rax), %xmm7
    maxsd   %xmm0, %xmm7
    divsd   %xmm7, %xmm6

    # c^2 for cell i
    movsd   40(%rax), %xmm11
    mulsd   %xmm2, %xmm11
    movsd   0(%rax), %xmm7
    maxsd   %xmm0, %xmm7
    divsd   %xmm7, %xmm11
    minsd   %xmm11, %xmm6

    # c^2 for cell i+1
    movsd   96(%rax), %xmm12
    mulsd   %xmm3, %xmm12
    movsd   56(%rax), %xmm7
    maxsd   %xmm0, %xmm7
    divsd   %xmm7, %xmm12
    minsd   %xmm12, %xmm6

    # cthr = -0.1 * sqrt(min c^2)
    sqrtsd  %xmm6, %xmm6
    mulsd   %xmm9, %xmm6

    # du = 0.5*(u(i+1)-u(i-1))
    movsd   64(%rax), %xmm7
    subsd   -48(%rax), %xmm7
    mulsd   %xmm8, %xmm7

    # cond1: dp >= pthr
    xorl    %r8d, %r8d
    comisd  %xmm5, %xmm4
    setae   %r8b
    # cond2: du <= cthr  <=> cthr >= du
    xorl    %r9d, %r9d
    comisd  %xmm7, %xmm6
    setae   %r9b
    andl    %r9d, %r8d
    movq    %r8, (%rdx,%rcx,8)

    addq    $56, %rax
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret
    .size spark_shockdetect, .-spark_shockdetect
    .section .note.GNU-stack,"",@progbits
