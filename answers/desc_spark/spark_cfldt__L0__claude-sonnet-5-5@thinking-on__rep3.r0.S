    .text
    .globl spark_cfldt
    .type spark_cfldt, @function
spark_cfldt:
    movsd   .Lone(%rip), %xmm2
    divsd   %xmm0, %xmm2            # inv = 1/dx
    xorpd   %xmm3, %xmm3            # maxrate = 0
    movsd   .Labs(%rip), %xmm7      # abs mask
.Lloop:
    movsd   8(%rsi), %xmm4
    andpd   %xmm7, %xmm4            # u = |vx|
    movsd   32(%rsi), %xmm5
    mulsd   40(%rsi), %xmm5
    divsd   (%rsi), %xmm5
    sqrtsd  %xmm5, %xmm5
    addsd   %xmm4, %xmm5
    mulsd   %xmm2, %xmm5            # rate
    movapd  %xmm5, %xmm6
    mulsd   %xmm1, %xmm6            # rate*cfl
    movapd  %xmm3, %xmm8
    mulsd   %xmm1, %xmm8            # maxrate*cfl
    ucomisd %xmm8, %xmm6
    jbe     .Lskip
    movapd  %xmm5, %xmm3
.Lskip:
    addq    $56, %rsi
    decq    %rdi
    jnz     .Lloop
    xorpd   %xmm4, %xmm4
    ucomisd %xmm4, %xmm3
    jp      .Ldiv
    je      .Lmax
.Ldiv:
    movapd  %xmm1, %xmm0
    divsd   %xmm3, %xmm0
    ret
.Lmax:
    movsd   .Ldbl_max(%rip), %xmm0
    ret
    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 8
.Lone:
    .double 1.0
.Labs:
    .quad 0x7FFFFFFFFFFFFFFF
.Ldbl_max:
    .quad 0x7FEFFFFFFFFFFFFF
    .section .note.GNU-stack,"",@progbits
