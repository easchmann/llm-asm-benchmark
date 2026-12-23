    .text
    .globl spark_cfldt
    .type spark_cfldt, @function
spark_cfldt:
    movsd   one(%rip), %xmm2
    divsd   %xmm0, %xmm2            # xmm2 = 1/dx
    xorpd   %xmm3, %xmm3            # maxrate = 0
    movsd   absmask(%rip), %xmm4
1:
    movsd   8(%rsi), %xmm5          # u
    andpd   %xmm4, %xmm5            # |u|
    movsd   32(%rsi), %xmm6         # p
    mulsd   40(%rsi), %xmm6         # gamma * p
    divsd   (%rsi), %xmm6           # / rho
    sqrtsd  %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    mulsd   %xmm2, %xmm5            # rate
    maxsd   %xmm5, %xmm3            # keep the larger value
    addq    $56, %rsi
    decq    %rdi
    jnz     1b
    xorpd   %xmm5, %xmm5
    ucomisd %xmm5, %xmm3
    jp      2f
    je      3f
2:
    movapd  %xmm1, %xmm0
    divsd   %xmm3, %xmm0
    ret
3:
    movsd   dblmax(%rip), %xmm0
    ret
    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 8
one:     .double 1.0
absmask: .quad 0x7FFFFFFFFFFFFFFF
dblmax:  .quad 0x7FEFFFFFFFFFFFFF
    .section .note.GNU-stack,"",@progbits
