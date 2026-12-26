    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function

.macro CS off, dst
    movsd   \off(%r8), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   \off+32(%r8), %xmm2
    mulsd   \off+40(%r8), %xmm2
    divsd   %xmm1, %xmm2
    sqrtsd  %xmm2, \dst
.endm

spark_shockdetect:
    # rdi=n, rsi=q, xmm0=tiny, rdx=shock
    movq    $0x3FE0000000000000, %rax
    movq    %rax, %xmm10            # 0.5
    movq    $0xBFB999999999999A, %rax
    movq    %rax, %xmm11            # -0.1
    movq    $0x7FFFFFFFFFFFFFFF, %rax
    movq    %rax, %xmm12            # abs mask
    movq    %rsi, %r8
    movq    %rdi, %rcx
1:
    CS 0, %xmm3
    CS 56, %xmm4
    minsd   %xmm4, %xmm3
    CS 112, %xmm4
    minsd   %xmm4, %xmm3            # min sound speed

    movsd   32(%r8), %xmm5
    movsd   88(%r8), %xmm6
    minsd   %xmm6, %xmm5            # careful: min of pressures
    movsd   144(%r8), %xmm6
    minsd   %xmm6, %xmm5            # min pressure

    movsd   144(%r8), %xmm8
    subsd   32(%r8), %xmm8
    andpd   %xmm12, %xmm8
    mulsd   %xmm10, %xmm8           # lhs1
    mulsd   %xmm10, %xmm5           # rhs1
    xorl    %eax, %eax
    ucomisd %xmm5, %xmm8
    setae   %al

    movsd   120(%r8), %xmm7
    subsd   8(%r8), %xmm7
    mulsd   %xmm10, %xmm7           # lhs2
    mulsd   %xmm11, %xmm3           # rhs2
    xorl    %r9d, %r9d
    ucomisd %xmm7, %xmm3
    setae   %r9b

    andl    %r9d, %eax
    movq    %rax, (%rdx)
    addq    $8, %rdx
    addq    $56, %r8
    decq    %rcx
    jnz     1b
    ret
    .size spark_shockdetect, .-spark_shockdetect
    .section .note.GNU-stack,"",@progbits
