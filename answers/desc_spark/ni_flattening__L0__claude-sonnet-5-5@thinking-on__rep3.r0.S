.text
.globl ni_flattening
.type ni_flattening, @function
ni_flattening:
    leaq 112(%rsi), %rsi
    movsd one(%rip), %xmm7
1:
    movsd 88(%rsi), %xmm0
    subsd -24(%rsi), %xmm0
    movsd 144(%rsi), %xmm1
    subsd -80(%rsi), %xmm1
    andpd absmask(%rip), %xmm0
    andpd absmask(%rip), %xmm1
    movsd %xmm7, %xmm8
    movsd 64(%rsi), %xmm2
    comisd 8(%rsi), %xmm2
    jae 2f
    maxsd tiny(%rip), %xmm1
    movapd %xmm0, %xmm3
    divsd %xmm1, %xmm3
    movsd c085(%rip), %xmm9
    subsd %xmm3, %xmm9
    divsd c010(%rip), %xmm9
    minsd %xmm7, %xmm9
    xorpd %xmm10, %xmm10
    maxsd %xmm10, %xmm9
    movsd 40(%rsi), %xmm4
    mulsd 32(%rsi), %xmm4
    divsd %xmm4, %xmm0
    movsd c075(%rip), %xmm6
    subsd %xmm0, %xmm6
    divsd c050(%rip), %xmm6
    minsd %xmm7, %xmm6
    movapd %xmm9, %xmm8
    maxsd %xmm6, %xmm8
    minsd %xmm7, %xmm8
2:
    movsd %xmm8, (%rdx)
    addq $8, %rdx
    addq $56, %rsi
    decq %rdi
    jnz 1b
    ret
.size ni_flattening, .-ni_flattening

.section .rodata
.p2align 4
absmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.p2align 3
one:   .double 1.0
tiny:  .double 1e-99
c085:  .double 0.85
c010:  .double 0.10
c075:  .double 0.75
c050:  .double 0.50
.section .note.GNU-stack,"",@progbits
