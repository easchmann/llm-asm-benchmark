    .text
    .globl spark_cfldt
    .type spark_cfldt, @function
spark_cfldt:
    movsd   .Lone(%rip), %xmm2
    divsd   %xmm0, %xmm2            # inv = 1/dx
    movsd   .Labs(%rip), %xmm6      # abs mask
    xorpd   %xmm3, %xmm3            # max rate = 0
.Lloop:
    movsd   8(%rsi), %xmm4
    andpd   %xmm6, %xmm4            # |u|
    movsd   32(%rsi), %xmm5
    mulsd   40(%rsi), %xmm5         # gamma*p
    divsd   (%rsi), %xmm5           # /rho
    sqrtsd  %xmm5, %xmm5
    addsd   %xmm5, %xmm4
    mulsd   %xmm2, %xmm4
    maxsd   %xmm4, %xmm3
    addq    $56, %rsi
    decq    %rdi
    jnz     .Lloop

    xorpd   %xmm5, %xmm5
    ucomisd %xmm5, %xmm3
    jne     .Lnormal
    jp      .Lnormal
    movsd   .Lmax(%rip), %xmm0
    ret
.Lnormal:
    movapd  %xmm1, %xmm0
    divsd   %xmm3, %xmm0
    ret
    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .balign 8
.Lone:
    .double 1.0
.Labs:
    .quad 0x7FFFFFFFFFFFFFFF
.Lmax:
    .quad 0x7FEFFFFFFFFFFFFF
    .section .note.GNU-stack,"",@progbits
