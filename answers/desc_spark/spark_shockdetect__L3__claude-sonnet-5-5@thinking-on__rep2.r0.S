    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function

.macro C2 off, dst
    movsd   \off+40(%rax), \dst
    mulsd   \off+32(%rax), \dst
    movsd   \off(%rax), %xmm2
    maxsd   %xmm0, %xmm2
    divsd   %xmm2, \dst
.endm

spark_shockdetect:
    movsd   .Lhalf(%rip), %xmm7
    movsd   .Lnegtenth(%rip), %xmm8
    movsd   .Labs(%rip), %xmm9
    leaq    56(%rsi), %rax
    xorl    %ecx, %ecx
1:
    # sound speeds squared
    C2 -56, %xmm6
    C2 0, %xmm1
    minsd   %xmm1, %xmm6
    C2 56, %xmm1
    minsd   %xmm1, %xmm6
    sqrtsd  %xmm6, %xmm6
    mulsd   %xmm8, %xmm6            # -0.1*cmin
    # pressure min
    movsd   -24(%rax), %xmm10       # p(i-1)
    movsd   32(%rax), %xmm11        # p(i)
    movsd   88(%rax), %xmm12        # p(i+1)
    movapd  %xmm10, %xmm5
    minsd   %xmm11, %xmm5
    minsd   %xmm12, %xmm5
    mulsd   %xmm7, %xmm5            # 0.5*pmin
    movapd  %xmm12, %xmm4
    subsd   %xmm10, %xmm4
    andpd   %xmm9, %xmm4
    mulsd   %xmm7, %xmm4            # 0.5*|dp|
    # velocity
    movsd   64(%rax), %xmm3         # u(i+1)
    subsd   -48(%rax), %xmm3        # - u(i-1)
    mulsd   %xmm7, %xmm3
    xorl    %r8d, %r8d
    ucomisd %xmm6, %xmm3
    setbe   %r8b
    xorl    %r9d, %r9d
    ucomisd %xmm5, %xmm4
    setae   %r9b
    andl    %r9d, %r8d
    movq    %r8, (%rdx,%rcx,8)
    addq    $56, %rax
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      1b
    ret

    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 16
.Labs:
    .quad 0x7fffffffffffffff
    .quad 0
.Lhalf:
    .double 0.5
.Lnegtenth:
    .double -0.1
    .section .note.GNU-stack,"",@progbits
