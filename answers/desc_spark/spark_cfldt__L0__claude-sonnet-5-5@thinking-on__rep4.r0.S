    .text
    .globl spark_cfldt
    .type spark_cfldt, @function
spark_cfldt:
    movsd   .Lone(%rip), %xmm2
    divsd   %xmm0, %xmm2            # inv = 1/dx
    xorpd   %xmm3, %xmm3            # maxrate = 0
    movsd   .Labs(%rip), %xmm7
.Lloop:
    movsd   8(%rsi), %xmm4
    andpd   %xmm7, %xmm4            # u = |vx|
    movsd   32(%rsi), %xmm5
    mulsd   40(%rsi), %xmm5         # gamma * pres
    divsd   (%rsi), %xmm5           # / dens
    sqrtsd  %xmm5, %xmm5
    addsd   %xmm5, %xmm4
    mulsd   %xmm2, %xmm4            # rate
    movapd  %xmm4, %xmm5
    mulsd   %xmm1, %xmm5            # rate*cfl
    movapd  %xmm3, %xmm6
    mulsd   %xmm1, %xmm6            # maxrate*cfl
    ucomisd %xmm6, %xmm5
    jbe     .Lskip
    movapd  %xmm4, %xmm3
.Lskip:
    addq    $56, %rsi
    decq    %rdi
    jnz     .Lloop
    xorpd   %xmm6, %xmm6
    ucomisd %xmm6, %xmm3
    jp      .Ldiv
    jne     .Ldiv
    movsd   .Lmax(%rip), %xmm0
    ret
.Ldiv:
    movapd  %xmm1, %xmm0
    divsd   %xmm3, %xmm0
    ret
    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 8
.Lone:
    .double 1.0
.Labs:
    .quad 0x7FFFFFFFFFFFFFFF
.Lmax:
    .quad 0x7FEFFFFFFFFFFFFF
    .section .note.GNU-stack,"",@progbits
