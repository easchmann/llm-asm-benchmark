    .text
    .globl spark_cfldt
    .type spark_cfldt, @function
spark_cfldt:
    movsd   .Lone(%rip), %xmm2
    divsd   %xmm0, %xmm2            # inv = 1/dx
    xorpd   %xmm3, %xmm3            # maxrate = 0
    movsd   .Labsmask(%rip), %xmm6
    movapd  %xmm6, %xmm7
    testq   %rdi, %rdi
    jle     .Lend
.Lloop:
    movsd   40(%rsi), %xmm4         # gamma
    mulsd   32(%rsi), %xmm4         # * p
    divsd   (%rsi), %xmm4           # / rho
    sqrtsd  %xmm4, %xmm4
    movsd   8(%rsi), %xmm5          # u
    andpd   %xmm7, %xmm5            # |u|
    addsd   %xmm5, %xmm4
    mulsd   %xmm2, %xmm4            # rate
    maxsd   %xmm4, %xmm3            # maxrate = max(rate, maxrate)
    addq    $56, %rsi
    decq    %rdi
    jnz     .Lloop
.Lend:
    xorpd   %xmm5, %xmm5
    ucomisd %xmm5, %xmm3
    jne     .Ldiv
    jp      .Ldiv
    movsd   .Ldblmax(%rip), %xmm0
    ret
.Ldiv:
    movapd  %xmm1, %xmm0
    divsd   %xmm3, %xmm0
    ret
    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
.Lone:
    .double 1.0
.Ldblmax:
    .quad 0x7FEFFFFFFFFFFFFF
    .section .note.GNU-stack,"",@progbits
