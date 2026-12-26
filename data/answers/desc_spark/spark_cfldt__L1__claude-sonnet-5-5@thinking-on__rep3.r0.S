    .text
    .globl spark_cfldt
    .type spark_cfldt, @function
spark_cfldt:
    movsd   .Lone(%rip), %xmm2
    divsd   %xmm0, %xmm2            # 1/dx
    xorpd   %xmm3, %xmm3            # maxrate = 0
    movsd   .Labsmask(%rip), %xmm5
.Lloop:
    movsd   8(%rsi), %xmm4          # u
    andpd   %xmm5, %xmm4            # |u|
    movsd   32(%rsi), %xmm6         # p
    mulsd   40(%rsi), %xmm6         # gamma * p
    divsd   (%rsi), %xmm6           # / rho
    sqrtsd  %xmm6, %xmm6
    addsd   %xmm6, %xmm4
    mulsd   %xmm2, %xmm4            # rate
    maxsd   %xmm4, %xmm3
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
    divsd   %xmm3, %xmm1
    movapd  %xmm1, %xmm0
    ret
    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 8
.Lone:
    .double 1.0
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF
.Ldblmax:
    .quad 0x7FEFFFFFFFFFFFFF

    .section .note.GNU-stack,"",@progbits
