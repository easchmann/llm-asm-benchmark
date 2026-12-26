    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function
spark_shockdetect:
    movsd   .Lhalf(%rip), %xmm12
    movsd   .Lm01(%rip), %xmm13
    movsd   .Labsm(%rip), %xmm14
    movq    %rsi, %r8
    testq   %rdi, %rdi
    jle     .Ldone

    # c of cell -1 -> xmm1
    movsd   32(%r8), %xmm1
    mulsd   40(%r8), %xmm1
    movsd   (%r8), %xmm5
    maxsd   %xmm0, %xmm5
    divsd   %xmm5, %xmm1
    sqrtsd  %xmm1, %xmm1
    # c of cell 0 -> xmm2
    movsd   88(%r8), %xmm2
    mulsd   96(%r8), %xmm2
    movsd   56(%r8), %xmm5
    maxsd   %xmm0, %xmm5
    divsd   %xmm5, %xmm2
    sqrtsd  %xmm2, %xmm2

.Lloop:
    # c of cell i+1 -> xmm3
    movsd   144(%r8), %xmm3
    mulsd   152(%r8), %xmm3
    movsd   112(%r8), %xmm5
    maxsd   %xmm0, %xmm5
    divsd   %xmm5, %xmm3
    sqrtsd  %xmm3, %xmm3

    # pmin
    movsd   32(%r8), %xmm6
    minsd   88(%r8), %xmm6
    minsd   144(%r8), %xmm6
    # cmin
    movaps  %xmm1, %xmm7
    minsd   %xmm2, %xmm7
    minsd   %xmm3, %xmm7

    # G = |0.5*(p2-p0)|
    movsd   144(%r8), %xmm8
    subsd   32(%r8), %xmm8
    mulsd   %xmm12, %xmm8
    andpd   %xmm14, %xmm8
    # 0.5*pmin <= G
    movaps  %xmm6, %xmm9
    mulsd   %xmm12, %xmm9
    cmplesd %xmm8, %xmm9

    # D = 0.5*(u2-u0)
    movsd   120(%r8), %xmm10
    subsd   8(%r8), %xmm10
    mulsd   %xmm12, %xmm10
    # D <= -0.1*cmin
    movaps  %xmm7, %xmm11
    mulsd   %xmm13, %xmm11
    cmplesd %xmm11, %xmm10

    andpd   %xmm10, %xmm9
    movq    %xmm9, %rax
    andl    $1, %eax
    movq    %rax, (%rdx)

    movaps  %xmm2, %xmm1
    movaps  %xmm3, %xmm2
    addq    $56, %r8
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lloop
.Ldone:
    ret
    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .balign 16
.Lhalf: .double 0.5
    .balign 8
.Lm01:  .double -0.1
    .balign 8
.Labsm: .quad 0x7fffffffffffffff
    .section .note.GNU-stack,"",@progbits
