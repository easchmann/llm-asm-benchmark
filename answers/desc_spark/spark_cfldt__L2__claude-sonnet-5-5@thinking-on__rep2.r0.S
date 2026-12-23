    .text
    .globl spark_cfldt
    .type spark_cfldt, @function
spark_cfldt:
    movabs $0x3FF0000000000000, %rax
    movq %rax, %xmm2
    divsd %xmm0, %xmm2              # lambda = 1/dx
    movabs $0x7FFFFFFFFFFFFFFF, %rax
    movq %rax, %xmm8                # abs mask
    xorpd %xmm3, %xmm3              # R*
    xorpd %xmm4, %xmm4              # cfl*R*
1:
    movsd 32(%rsi), %xmm5
    mulsd 40(%rsi), %xmm5
    divsd (%rsi), %xmm5
    sqrtsd %xmm5, %xmm5
    movsd 8(%rsi), %xmm6
    andpd %xmm8, %xmm6
    addsd %xmm6, %xmm5
    mulsd %xmm2, %xmm5              # R_i
    movapd %xmm5, %xmm7
    mulsd %xmm1, %xmm7              # cfl*R_i
    ucomisd %xmm4, %xmm7
    jbe 2f
    movapd %xmm5, %xmm3
    movapd %xmm7, %xmm4
2:
    addq $56, %rsi
    decq %rdi
    jnz 1b
    xorpd %xmm6, %xmm6
    ucomisd %xmm6, %xmm3
    jp 3f
    je 4f
3:
    movapd %xmm1, %xmm0
    divsd %xmm3, %xmm0
    ret
4:
    movabs $0x7FEFFFFFFFFFFFFF, %rax
    movq %rax, %xmm0
    ret
    .size spark_cfldt, .-spark_cfldt
    .section .note.GNU-stack,"",@progbits
