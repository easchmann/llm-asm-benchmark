    .text
    .globl spark_cfldt
    .type spark_cfldt, @function
spark_cfldt:
    movsd   one(%rip), %xmm2
    divsd   %xmm0, %xmm2            # lambda = 1/dx
    xorpd   %xmm3, %xmm3            # R*
    xorpd   %xmm4, %xmm4            # cfl*R*
    movapd  absmask(%rip), %xmm8
1:
    movsd   32(%rsi), %xmm5
    mulsd   40(%rsi), %xmm5
    divsd   (%rsi), %xmm5
    sqrtsd  %xmm5, %xmm5
    movsd   8(%rsi), %xmm6
    andpd   %xmm8, %xmm6
    addsd   %xmm6, %xmm5
    mulsd   %xmm2, %xmm5            # R_i
    movapd  %xmm5, %xmm6
    mulsd   %xmm1, %xmm6            # cfl*R_i
    ucomisd %xmm4, %xmm6
    jbe     2f
    movapd  %xmm6, %xmm4
    movapd  %xmm5, %xmm3
2:
    addq    $56, %rsi
    decq    %rdi
    jnz     1b
    xorpd   %xmm7, %xmm7
    ucomisd %xmm7, %xmm3
    jne     3f
    jp      3f
    movsd   dmax(%rip), %xmm0
    ret
3:
    movapd  %xmm1, %xmm0
    divsd   %xmm3, %xmm0
    ret
    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 16
absmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
one:
    .double 1.0
dmax:
    .quad 0x7fefffffffffffff
    .section .note.GNU-stack,"",@progbits
