    .text
    .globl spark_cfldt
    .type spark_cfldt, @function
spark_cfldt:
    movsd   .LCone(%rip), %xmm2
    divsd   %xmm0, %xmm2            # 1/dx
    xorpd   %xmm3, %xmm3            # maxrate = 0
    pcmpeqd %xmm6, %xmm6
    psrlq   $1, %xmm6               # abs mask
1:
    movsd   8(%rsi), %xmm4
    andpd   %xmm6, %xmm4            # |u|
    movsd   32(%rsi), %xmm5
    mulsd   40(%rsi), %xmm5         # gamma * p
    divsd   (%rsi), %xmm5           # / rho
    sqrtsd  %xmm5, %xmm5
    addsd   %xmm5, %xmm4
    mulsd   %xmm2, %xmm4            # rate
    maxsd   %xmm4, %xmm3            # maxrate = max(maxrate, rate)
    addq    $56, %rsi
    decq    %rdi
    jnz     1b

    xorpd   %xmm4, %xmm4
    ucomisd %xmm4, %xmm3
    jne     2f
    jp      2f
    movsd   .LCmax(%rip), %xmm0
    ret
2:
    divsd   %xmm3, %xmm1
    movapd  %xmm1, %xmm0
    ret
    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 8
.LCone:
    .double 1.0
.LCmax:
    .quad 0x7FEFFFFFFFFFFFFF
    .section .note.GNU-stack,"",@progbits
