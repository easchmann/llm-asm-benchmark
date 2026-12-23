    .text
    .globl  spark_shockdetect
    .type   spark_shockdetect, @function
# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
# rdi = n, rsi = q, xmm0 = tiny, rdx = shock
spark_shockdetect:
    movq    %rsi, %r8               # r8 -> cell i-1 (starts at cell -1)

    # c[-1] -> xmm1
    movsd   40(%r8), %xmm1
    mulsd   32(%r8), %xmm1
    movsd   0(%r8), %xmm4
    maxsd   %xmm0, %xmm4
    divsd   %xmm4, %xmm1
    sqrtsd  %xmm1, %xmm1

    # c[0] -> xmm2
    movsd   96(%r8), %xmm2
    mulsd   88(%r8), %xmm2
    movsd   56(%r8), %xmm4
    maxsd   %xmm0, %xmm4
    divsd   %xmm4, %xmm2
    sqrtsd  %xmm2, %xmm2

    movsd   .LC_half(%rip), %xmm8
    movsd   .LC_tenth(%rip), %xmm9
    movapd  .LC_abs(%rip), %xmm10
    movapd  .LC_sign(%rip), %xmm11

    xorl    %ecx, %ecx
.Lloop:
    # c[i+1] -> xmm3  (cell i+1 at r8+112)
    movsd   152(%r8), %xmm3
    mulsd   144(%r8), %xmm3
    movsd   112(%r8), %xmm4
    maxsd   %xmm0, %xmm4
    divsd   %xmm4, %xmm3
    sqrtsd  %xmm3, %xmm3

    # 0.5 * pmin -> xmm4
    movsd   32(%r8), %xmm4
    minsd   88(%r8), %xmm4
    minsd   144(%r8), %xmm4
    mulsd   %xmm8, %xmm4

    # grad -> xmm5
    movsd   144(%r8), %xmm5
    subsd   32(%r8), %xmm5
    mulsd   %xmm8, %xmm5
    andpd   %xmm10, %xmm5

    ucomisd %xmm4, %xmm5            # grad >= 0.5*pmin
    setae   %al

    # -(0.1*cmin) -> xmm6
    movapd  %xmm1, %xmm6
    minsd   %xmm2, %xmm6
    minsd   %xmm3, %xmm6
    mulsd   %xmm9, %xmm6
    xorpd   %xmm11, %xmm6

    # div -> xmm7
    movsd   120(%r8), %xmm7
    subsd   8(%r8), %xmm7
    mulsd   %xmm8, %xmm7

    ucomisd %xmm7, %xmm6            # -(0.1*cmin) >= div
    setae   %r9b
    andb    %al, %r9b
    movzbl  %r9b, %r9d
    movq    %r9, (%rdx,%rcx,8)

    movapd  %xmm2, %xmm1
    movapd  %xmm3, %xmm2
    addq    $56, %r8
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

    ret
    .size   spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .balign 16
.LC_abs:
    .quad   0x7fffffffffffffff, 0x7fffffffffffffff
.LC_sign:
    .quad   0x8000000000000000, 0x8000000000000000
.LC_half:
    .double 0.5
.LC_tenth:
    .double 0.1

    .section .note.GNU-stack,"",@progbits
