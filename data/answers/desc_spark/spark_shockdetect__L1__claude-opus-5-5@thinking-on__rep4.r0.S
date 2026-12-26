    .text
    .globl  spark_shockdetect
    .type   spark_shockdetect, @function
# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
#   rdi = n, rsi = q, xmm0 = tiny, rdx = shock
spark_shockdetect:
    movapd  %xmm0, %xmm8              # tiny

    # c of cell -1 (at q+0)
    movsd   40(%rsi), %xmm1
    mulsd   32(%rsi), %xmm1
    movsd   0(%rsi), %xmm4
    maxsd   %xmm8, %xmm4
    divsd   %xmm4, %xmm1
    sqrtsd  %xmm1, %xmm1

    # c of cell 0 (at q+56)
    movsd   96(%rsi), %xmm2
    mulsd   88(%rsi), %xmm2
    movsd   56(%rsi), %xmm4
    maxsd   %xmm8, %xmm4
    divsd   %xmm4, %xmm2
    sqrtsd  %xmm2, %xmm2

    movsd   .Lhalf(%rip), %xmm12
    movsd   .Ltenth(%rip), %xmm13
    movsd   .Labsmask(%rip), %xmm14
    movsd   .Lsignmask(%rip), %xmm15

.Lloop:
    # rsi -> cell i-1, rsi+56 -> cell i, rsi+112 -> cell i+1
    # c of cell i+1
    movsd   152(%rsi), %xmm3
    mulsd   144(%rsi), %xmm3
    movsd   112(%rsi), %xmm4
    maxsd   %xmm8, %xmm4
    divsd   %xmm4, %xmm3
    sqrtsd  %xmm3, %xmm3

    # cmin
    movapd  %xmm1, %xmm5
    minsd   %xmm2, %xmm5
    minsd   %xmm3, %xmm5

    # pmin
    movsd   32(%rsi), %xmm6
    minsd   88(%rsi), %xmm6
    minsd   144(%rsi), %xmm6

    # div = 0.5*(u[i+1]-u[i-1])
    movsd   120(%rsi), %xmm7
    subsd   8(%rsi), %xmm7
    mulsd   %xmm12, %xmm7

    # grad = |0.5*(p[i+1]-p[i-1])|
    movsd   144(%rsi), %xmm9
    subsd   32(%rsi), %xmm9
    mulsd   %xmm12, %xmm9
    andpd   %xmm14, %xmm9

    # cond1: 0.5*pmin <= grad
    mulsd   %xmm12, %xmm6
    movapd  %xmm6, %xmm10
    cmplesd %xmm9, %xmm10

    # cond2: div <= -(0.1*cmin)
    mulsd   %xmm13, %xmm5
    xorpd   %xmm15, %xmm5
    movapd  %xmm7, %xmm11
    cmplesd %xmm5, %xmm11

    andpd   %xmm10, %xmm11
    movq    %xmm11, %rax
    andl    $1, %eax
    movq    %rax, (%rdx)

    movapd  %xmm2, %xmm1
    movapd  %xmm3, %xmm2
    addq    $56, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lloop

    ret
    .size   spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align  16
.Lhalf:
    .double 0.5
    .double 0.5
.Ltenth:
    .double 0.1
    .double 0.1
.Labsmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.Lsignmask:
    .quad   0x8000000000000000
    .quad   0x8000000000000000

    .section .note.GNU-stack,"",@progbits
