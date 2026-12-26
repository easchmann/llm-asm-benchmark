    .text
    .globl spark_cfldt
    .type spark_cfldt, @function
spark_cfldt:
    movsd   .Lone(%rip), %xmm2
    divsd   %xmm0, %xmm2            # inv = 1/dx
    movsd   .Lmask(%rip), %xmm4     # abs mask
    xorpd   %xmm3, %xmm3            # max rate = 0
    xorpd   %xmm7, %xmm7
.Lloop:
    movsd   40(%rsi), %xmm5         # gamma
    mulsd   32(%rsi), %xmm5         # * p
    divsd   (%rsi), %xmm5           # / rho
    sqrtsd  %xmm5, %xmm5            # sound speed
    movsd   8(%rsi), %xmm6
    andpd   %xmm4, %xmm6            # |u|
    addsd   %xmm6, %xmm5
    mulsd   %xmm2, %xmm5            # rate
    maxsd   %xmm5, %xmm3
    addq    $56, %rsi
    decq    %rdi
    jnz     .Lloop

    ucomisd %xmm7, %xmm3
    jne     .Lnonzero
    jp      .Lnonzero
    movsd   .Lmax(%rip), %xmm0
    ret
.Lnonzero:
    movapd  %xmm1, %xmm0
    divsd   %xmm3, %xmm0
    ret
    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 8
.Lone:  .double 1.0
.Lmask: .quad 0x7fffffffffffffff
.Lmax:  .quad 0x7fefffffffffffff
    .section .note.GNU-stack,"",@progbits
