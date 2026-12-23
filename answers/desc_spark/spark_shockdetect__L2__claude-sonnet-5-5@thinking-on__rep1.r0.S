    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function

.macro CSOUND off, dst
    movsd   \off(%rax), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   \off+40(%rax), \dst
    mulsd   \off+32(%rax), \dst
    divsd   %xmm1, \dst
    sqrtsd  \dst, \dst
.endm

spark_shockdetect:
    movsd   .Lhalf(%rip), %xmm10
    movsd   .Lneg01(%rip), %xmm11
    movsd   .Labs(%rip), %xmm12
    movq    %rsi, %rax
    xorl    %ecx, %ecx
1:
    CSOUND  0, %xmm4
    CSOUND  56, %xmm5
    CSOUND  112, %xmm6
    minsd   %xmm5, %xmm4
    minsd   %xmm6, %xmm4
    movsd   32(%rax), %xmm7
    minsd   88(%rax), %xmm7
    minsd   144(%rax), %xmm7
    movsd   120(%rax), %xmm8
    subsd   8(%rax), %xmm8
    mulsd   %xmm10, %xmm8
    movsd   144(%rax), %xmm9
    subsd   32(%rax), %xmm9
    andpd   %xmm12, %xmm9
    mulsd   %xmm10, %xmm9
    mulsd   %xmm10, %xmm7
    cmplesd %xmm9, %xmm7
    mulsd   %xmm11, %xmm4
    cmplesd %xmm4, %xmm8
    andpd   %xmm8, %xmm7
    movq    %xmm7, %r8
    andl    $1, %r8d
    movq    %r8, (%rdx,%rcx,8)
    addq    $56, %rax
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      1b
    ret

    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 16
.Lhalf:  .double 0.5
    .align 8
.Lneg01: .double -0.1
    .align 16
.Labs:   .quad 0x7fffffffffffffff
    .quad 0
    .section .note.GNU-stack,"",@progbits
