    .text
    .globl spark_cfldt
    .type spark_cfldt, @function
spark_cfldt:
    movsd   .Lone(%rip), %xmm2
    divsd   %xmm0, %xmm2            # inv = 1/dx
    xorpd   %xmm3, %xmm3            # maxrate = 0
    movapd  .Lmask(%rip), %xmm6
.Lloop:
    movsd   8(%rsi), %xmm4
    andpd   %xmm6, %xmm4            # |vx|
    movsd   32(%rsi), %xmm5
    mulsd   40(%rsi), %xmm5         # gamma * pres
    divsd   (%rsi), %xmm5           # / dens
    sqrtsd  %xmm5, %xmm5
    addsd   %xmm5, %xmm4
    mulsd   %xmm2, %xmm4            # rate
    movapd  %xmm4, %xmm5
    mulsd   %xmm1, %xmm5            # rate*cfl
    movapd  %xmm3, %xmm7
    mulsd   %xmm1, %xmm7            # maxrate*cfl
    ucomisd %xmm7, %xmm5
    jbe     .Lskip
    movapd  %xmm4, %xmm3
.Lskip:
    addq    $56, %rsi
    decq    %rdi
    jnz     .Lloop

    xorpd   %xmm7, %xmm7
    ucomisd %xmm7, %xmm3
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
    .p2align 4
.Lmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
.Lone:
    .double 1.0
.Ldblmax:
    .quad 0x7FEFFFFFFFFFFFFF
    .section .note.GNU-stack,"",@progbits
