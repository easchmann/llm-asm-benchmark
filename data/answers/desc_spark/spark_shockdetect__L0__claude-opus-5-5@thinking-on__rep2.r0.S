    .text
    .globl  spark_shockdetect
    .type   spark_shockdetect, @function
# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
# rdi = n, rsi = q, xmm0 = tiny, rdx = shock
spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone

    movsd   .LC_half(%rip), %xmm8       # 0.5
    movsd   .LC_tenth(%rip), %xmm9      # 0.1
    movapd  .LC_absmask(%rip), %xmm10   # abs mask
    movapd  .LC_signmask(%rip), %xmm11  # sign mask
    movsd   .LC_dblmax(%rip), %xmm12    # DBL_MAX

    xorq    %rcx, %rcx
.Lloop:
    # rsi points to cell i-1; cells i, i+1 are at +56, +112
    movapd  %xmm12, %xmm1               # minp
    movapd  %xmm12, %xmm2               # minc

    # cell i-1
    movsd   0(%rsi), %xmm3
    maxsd   %xmm0, %xmm3                # r > tiny ? r : tiny
    movsd   40(%rsi), %xmm4
    mulsd   32(%rsi), %xmm4
    divsd   %xmm3, %xmm4
    sqrtsd  %xmm4, %xmm4
    minsd   32(%rsi), %xmm1
    minsd   %xmm4, %xmm2

    # cell i
    movsd   56(%rsi), %xmm3
    maxsd   %xmm0, %xmm3
    movsd   96(%rsi), %xmm4
    mulsd   88(%rsi), %xmm4
    divsd   %xmm3, %xmm4
    sqrtsd  %xmm4, %xmm4
    minsd   88(%rsi), %xmm1
    minsd   %xmm4, %xmm2

    # cell i+1
    movsd   112(%rsi), %xmm3
    maxsd   %xmm0, %xmm3
    movsd   152(%rsi), %xmm4
    mulsd   144(%rsi), %xmm4
    divsd   %xmm3, %xmm4
    sqrtsd  %xmm4, %xmm4
    minsd   144(%rsi), %xmm1
    minsd   %xmm4, %xmm2

    # divv = 0.5 * (velx(i+1) - velx(i-1))
    movsd   120(%rsi), %xmm5
    subsd   8(%rsi), %xmm5
    mulsd   %xmm8, %xmm5

    # gradp = |0.5 * (pres(i+1) - pres(i-1))|
    movsd   144(%rsi), %xmm6
    subsd   32(%rsi), %xmm6
    mulsd   %xmm8, %xmm6
    andpd   %xmm10, %xmm6

    # 0.5*minp
    mulsd   %xmm8, %xmm1
    # -(0.1*minc)
    mulsd   %xmm9, %xmm2
    xorpd   %xmm11, %xmm2

    ucomisd %xmm1, %xmm6                # gradp >= 0.5*minp
    setae   %al
    ucomisd %xmm5, %xmm2                # -(0.1*minc) >= divv
    setae   %r8b
    andb    %r8b, %al
    movzbq  %al, %rax
    movq    %rax, (%rdx,%rcx,8)

    addq    $56, %rsi
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop
.Ldone:
    ret
    .size   spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 16
.LC_absmask:
    .quad   0x7fffffffffffffff, 0x7fffffffffffffff
.LC_signmask:
    .quad   0x8000000000000000, 0x8000000000000000
.LC_half:
    .double 0.5
.LC_tenth:
    .double 0.1
.LC_dblmax:
    .quad   0x7fefffffffffffff

    .section .note.GNU-stack,"",@progbits
