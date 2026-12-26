    .text
    .globl spark_cfldt
    .type spark_cfldt, @function
spark_cfldt:
    # rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
    movsd   .Lone(%rip), %xmm3
    divsd   %xmm0, %xmm3            # inv = 1/dx
    movsd   .Labsmask(%rip), %xmm6  # abs mask
    xorpd   %xmm2, %xmm2            # max rate = 0
.Lloop:
    movsd   8(%rsi), %xmm4          # u
    andpd   %xmm6, %xmm4            # |u|
    movsd   32(%rsi), %xmm5         # p
    mulsd   40(%rsi), %xmm5         # gamma*p
    divsd   (%rsi), %xmm5           # /rho
    sqrtsd  %xmm5, %xmm5            # c
    addsd   %xmm5, %xmm4
    mulsd   %xmm3, %xmm4            # rate
    maxsd   %xmm4, %xmm2
    addq    $56, %rsi
    decq    %rdi
    jnz     .Lloop

    xorpd   %xmm5, %xmm5
    ucomisd %xmm5, %xmm2
    jne     .Lcompute
    jp      .Lcompute
    movsd   .Ldblmax(%rip), %xmm0
    ret
.Lcompute:
    divsd   %xmm2, %xmm1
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
