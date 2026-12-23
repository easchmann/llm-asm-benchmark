    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function

.macro CS off, dst
    movsd   \off(%rax), %xmm6
    maxsd   %xmm0, %xmm6
    movsd   \off+40(%rax), \dst
    mulsd   \off+32(%rax), \dst
    divsd   %xmm6, \dst
    sqrtsd  \dst, \dst
.endm

spark_shockdetect:
    movq    %rsi, %rax
    CS      0, %xmm8
    CS      56, %xmm9
.Lloop:
    CS      112, %xmm10
    # pmin
    movsd   32(%rax), %xmm1
    minsd   88(%rax), %xmm1
    minsd   144(%rax), %xmm1
    # cmin
    movapd  %xmm8, %xmm2
    minsd   %xmm9, %xmm2
    minsd   %xmm10, %xmm2
    # G = 0.5*|p_r - p_l|
    movsd   144(%rax), %xmm3
    subsd   32(%rax), %xmm3
    andpd   .Labsmask(%rip), %xmm3
    mulsd   .Lhalf(%rip), %xmm3
    # D = 0.5*(u_r - u_l)
    movsd   120(%rax), %xmm4
    subsd   8(%rax), %xmm4
    mulsd   .Lhalf(%rip), %xmm4
    # thresholds
    mulsd   .Lhalf(%rip), %xmm1
    mulsd   .Lmtenth(%rip), %xmm2
    # cond1: 0.5*pmin <= G
    cmplesd %xmm3, %xmm1
    # cond2: D <= -0.1*cmin
    cmplesd %xmm2, %xmm4
    andpd   %xmm4, %xmm1
    movq    %xmm1, %rcx
    negq    %rcx
    movq    %rcx, (%rdx)
    movapd  %xmm9, %xmm8
    movapd  %xmm10, %xmm9
    addq    $56, %rax
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lloop
    ret

    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.Lhalf:
    .double 0.5
.Lmtenth:
    .double -0.1
    .section .note.GNU-stack,"",@progbits
