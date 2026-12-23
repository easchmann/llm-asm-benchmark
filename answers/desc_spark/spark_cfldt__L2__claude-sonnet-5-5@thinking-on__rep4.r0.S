    .text
    .globl spark_cfldt
    .type spark_cfldt, @function
spark_cfldt:
    movabs $0x3FF0000000000000, %rax
    movq %rax, %xmm7
    divsd %xmm0, %xmm7          # lambda = 1/dx
    movabs $0x7FFFFFFFFFFFFFFF, %rax
    movq %rax, %xmm6            # abs mask
    xorpd %xmm4, %xmm4          # R*
    xorpd %xmm5, %xmm5          # cfl*R*
1:
    movsd 32(%rsi), %xmm2
    mulsd 40(%rsi), %xmm2
    divsd (%rsi), %xmm2
    sqrtsd %xmm2, %xmm2
    movsd 8(%rsi), %xmm3
    andpd %xmm6, %xmm3
    addsd %xmm3, %xmm2
    mulsd %xmm7, %xmm2          # R_i
    movapd %xmm2, %xmm3
    mulsd %xmm1, %xmm3          # cfl*R_i
    ucomisd %xmm5, %xmm3
    jbe 2f
    movapd %xmm2, %xmm4
    movapd %xmm3, %xmm5
2:
    addq $56, %rsi
    decq %rdi
    jnz 1b
    xorpd %xmm2, %xmm2
    ucomisd %xmm2, %xmm4
    jne 3f
    jp 3f
    movabs $0x7FEFFFFFFFFFFFFF, %rax
    movq %rax, %xmm0
    ret
3:
    divsd %xmm4, %xmm1
    movapd %xmm1, %xmm0
    ret
    .size spark_cfldt, .-spark_cfldt
    .section .note.GNU-stack,"",@progbits
