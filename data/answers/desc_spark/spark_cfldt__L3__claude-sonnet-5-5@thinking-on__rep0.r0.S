.text
.globl spark_cfldt
.type spark_cfldt, @function
spark_cfldt:
    movabs $0x3FF0000000000000, %rax
    movq %rax, %xmm2
    divsd %xmm0, %xmm2          # xmm2 = 1/dx
    pcmpeqd %xmm3, %xmm3
    psrlq $1, %xmm3             # abs mask
    xorpd %xmm4, %xmm4          # max rate
1:
    movsd 8(%rsi), %xmm5
    andpd %xmm3, %xmm5          # |u|
    movsd 32(%rsi), %xmm6
    mulsd 40(%rsi), %xmm6       # p*gamma
    divsd (%rsi), %xmm6         # /rho
    sqrtsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    mulsd %xmm2, %xmm5
    maxsd %xmm5, %xmm4
    addq $56, %rsi
    decq %rdi
    jnz 1b
    xorpd %xmm5, %xmm5
    ucomisd %xmm5, %xmm4
    ja 2f
    movabs $0x7FEFFFFFFFFFFFFF, %rax
    movq %rax, %xmm0
    ret
2:
    movapd %xmm1, %xmm0
    divsd %xmm4, %xmm0
    ret
.size spark_cfldt, .-spark_cfldt
.section .note.GNU-stack,"",@progbits
