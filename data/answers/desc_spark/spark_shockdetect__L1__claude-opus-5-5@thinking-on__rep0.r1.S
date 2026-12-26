    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function
# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
# rdi = n, rsi = q, xmm0 = tiny, rdx = shock
spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rsi, %r8               # r8 -> cell i-1 (starts at cell -1)

    # c of cell -1 -> xmm1
    movsd   0(%r8), %xmm5
    maxsd   %xmm0, %xmm5
    movsd   48(%r8), %xmm6
    mulsd   32(%r8), %xmm6
    divsd   %xmm5, %xmm6
    sqrtsd  %xmm6, %xmm1

    # c of cell 0 -> xmm2
    movsd   56(%r8), %xmm5
    maxsd   %xmm0, %xmm5
    movsd   104(%r8), %xmm6
    mulsd   88(%r8), %xmm6
    divsd   %xmm5, %xmm6
    sqrtsd  %xmm6, %xmm2

    movsd   .Lhalf(%rip), %xmm10
    movsd   .Ltenth(%rip), %xmm11
    movapd  .Labsmask(%rip), %xmm12
    movapd  .Lsignmask(%rip), %xmm13

    xorq    %rcx, %rcx              # i = 0
.Lloop:
    # c of cell i+1 -> xmm3 (cell at r8+112)
    movsd   112(%r8), %xmm5
    maxsd   %xmm0, %xmm5
    movsd   160(%r8), %xmm6
    mulsd   144(%r8), %xmm6
    divsd   %xmm5, %xmm6
    sqrtsd  %xmm6, %xmm3

    # NaN check on c values (sum is NaN if any is NaN)
    movapd  %xmm1, %xmm14
    addsd   %xmm2, %xmm14
    addsd   %xmm3, %xmm14

    # cmin -> xmm4
    movapd  %xmm1, %xmm4
    minsd   %xmm2, %xmm4
    minsd   %xmm3, %xmm4
    mulsd   %xmm11, %xmm4           # 0.1*cmin
    xorpd   %xmm13, %xmm4           # -(0.1*cmin)

    # pmin -> xmm7
    movsd   32(%r8), %xmm7
    movapd  %xmm7, %xmm15
    addsd   88(%r8), %xmm15
    addsd   144(%r8), %xmm15        # NaN check on p values
    minsd   88(%r8), %xmm7
    minsd   144(%r8), %xmm7
    mulsd   %xmm10, %xmm7           # 0.5*pmin

    # grad -> xmm8
    movsd   144(%r8), %xmm8
    subsd   32(%r8), %xmm8
    mulsd   %xmm10, %xmm8
    andpd   %xmm12, %xmm8

    # div -> xmm9
    movsd   120(%r8), %xmm9
    subsd   8(%r8), %xmm9
    mulsd   %xmm10, %xmm9

    xorl    %eax, %eax
    xorl    %r9d, %r9d
    xorl    %r10d, %r10d
    xorl    %r11d, %r11d
    ucomisd %xmm7, %xmm8            # grad >= 0.5*pmin
    setae   %al
    ucomisd %xmm9, %xmm4            # -(0.1*cmin) >= div
    setae   %r9b
    ucomisd %xmm14, %xmm14          # c values ordered?
    setnp   %r10b
    ucomisd %xmm15, %xmm15          # p values ordered?
    setnp   %r11b
    andl    %r9d, %eax
    andl    %r10d, %eax
    andl    %r11d, %eax
    movq    %rax, (%rdx,%rcx,8)

    # slide window
    movapd  %xmm2, %xmm1
    movapd  %xmm3, %xmm2
    addq    $56, %r8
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
    .align 8
.Lhalf:
    .double 0.5
.Ltenth:
    .double 0.1

    .section .note.GNU-stack,"",@progbits
