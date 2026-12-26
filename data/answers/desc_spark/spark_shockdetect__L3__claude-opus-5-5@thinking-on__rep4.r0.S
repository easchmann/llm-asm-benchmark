    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lhalf:
    .double 0.5
.Lm01:
    .double -0.1

    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function
# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
# rdi = n, rsi = q, xmm0 = tiny, rdx = shock
spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone
    xorq    %rcx, %rcx              # i = 0
    movq    %rsi, %r8               # r8 -> cell i-1
    movsd   .Lhalf(%rip), %xmm14
    movapd  .Labsmask(%rip), %xmm15
    movsd   .Lm01(%rip), %xmm13
.Lloop:
    # pressures
    movsd   32(%r8), %xmm1          # pL
    movsd   88(%r8), %xmm2          # pC
    movsd   144(%r8), %xmm3         # pR

    # condition 1: 0.5*|pR - pL| >= 0.5*min(pL,pC,pR)
    movapd  %xmm3, %xmm4
    subsd   %xmm1, %xmm4
    andpd   %xmm15, %xmm4
    mulsd   %xmm14, %xmm4
    movapd  %xmm1, %xmm5
    minsd   %xmm2, %xmm5
    minsd   %xmm3, %xmm5
    mulsd   %xmm14, %xmm5
    ucomisd %xmm5, %xmm4
    setae   %al

    # sound speed of cell i-1
    movsd   0(%r8), %xmm6
    maxsd   %xmm0, %xmm6            # max(rho, tiny)
    movsd   40(%r8), %xmm7          # gamma
    mulsd   %xmm1, %xmm7
    divsd   %xmm6, %xmm7
    sqrtsd  %xmm7, %xmm7

    # sound speed of cell i
    movsd   56(%r8), %xmm6
    maxsd   %xmm0, %xmm6
    movsd   96(%r8), %xmm8
    mulsd   %xmm2, %xmm8
    divsd   %xmm6, %xmm8
    sqrtsd  %xmm8, %xmm8

    # sound speed of cell i+1
    movsd   112(%r8), %xmm6
    maxsd   %xmm0, %xmm6
    movsd   152(%r8), %xmm9
    mulsd   %xmm3, %xmm9
    divsd   %xmm6, %xmm9
    sqrtsd  %xmm9, %xmm9

    # cmin
    minsd   %xmm8, %xmm7
    minsd   %xmm9, %xmm7
    mulsd   %xmm13, %xmm7           # -0.1*cmin

    # 0.5*(uR - uL)
    movsd   120(%r8), %xmm11
    subsd   8(%r8), %xmm11
    mulsd   %xmm14, %xmm11

    # condition 2: 0.5*du <= -0.1*cmin  <=>  (-0.1*cmin) >= 0.5*du
    ucomisd %xmm11, %xmm7
    setae   %r9b

    andb    %r9b, %al
    movzbq  %al, %rax
    movq    %rax, (%rdx,%rcx,8)

    addq    $56, %r8
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop
.Ldone:
    ret
    .size spark_shockdetect, .-spark_shockdetect

    .section .note.GNU-stack,"",@progbits
