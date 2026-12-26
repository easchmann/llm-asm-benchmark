    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function
# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
# rdi = n, rsi = q, xmm0 = tiny, rdx = shock
spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone
    movsd   .Lhalf(%rip), %xmm10
    movsd   .Ltenth(%rip), %xmm11
    movsd   .Ldblmax(%rip), %xmm12
    movapd  .Labsmask(%rip), %xmm13
    movapd  .Lsignmask(%rip), %xmm14
    xorl    %ecx, %ecx
.Lloop:
    # pressures of cells i-1, i, i+1 (rsi points at cell i-1)
    movsd   32(%rsi), %xmm1
    movsd   88(%rsi), %xmm2
    movsd   144(%rsi), %xmm3

    # minp
    movapd  %xmm12, %xmm4
    minsd   %xmm1, %xmm4
    minsd   %xmm2, %xmm4
    minsd   %xmm3, %xmm4

    # minc
    movapd  %xmm12, %xmm7

    movsd   0(%rsi), %xmm5
    maxsd   %xmm0, %xmm5
    movsd   40(%rsi), %xmm6
    mulsd   32(%rsi), %xmm6
    divsd   %xmm5, %xmm6
    sqrtsd  %xmm6, %xmm6
    minsd   %xmm6, %xmm7

    movsd   56(%rsi), %xmm5
    maxsd   %xmm0, %xmm5
    movsd   96(%rsi), %xmm6
    mulsd   88(%rsi), %xmm6
    divsd   %xmm5, %xmm6
    sqrtsd  %xmm6, %xmm6
    minsd   %xmm6, %xmm7

    movsd   112(%rsi), %xmm5
    maxsd   %xmm0, %xmm5
    movsd   152(%rsi), %xmm6
    mulsd   144(%rsi), %xmm6
    divsd   %xmm5, %xmm6
    sqrtsd  %xmm6, %xmm6
    minsd   %xmm6, %xmm7

    # gradp = |0.5*(p2 - p0)|
    subsd   %xmm1, %xmm3
    mulsd   %xmm10, %xmm3
    andpd   %xmm13, %xmm3
    # 0.5*minp
    mulsd   %xmm10, %xmm4
    ucomisd %xmm4, %xmm3
    setae   %al

    # divv = 0.5*(u2 - u0)
    movsd   120(%rsi), %xmm8
    subsd   8(%rsi), %xmm8
    mulsd   %xmm10, %xmm8
    # t = -(0.1*minc)
    mulsd   %xmm11, %xmm7
    xorpd   %xmm14, %xmm7
    ucomisd %xmm8, %xmm7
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
    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lsignmask:
    .quad 0x8000000000000000, 0x8000000000000000
.Lhalf:
    .double 0.5
.Ltenth:
    .double 0.1
.Ldblmax:
    .quad 0x7fefffffffffffff

    .section .note.GNU-stack,"",@progbits
