    .text
    .globl spark_cfldt
    .type spark_cfldt, @function
spark_cfldt:
    movabsq $0x7fffffffffffffff, %rax
    movq    %rax, %xmm6            # abs mask
    movsd   .Lone(%rip), %xmm7
    divsd   %xmm0, %xmm7           # xmm7 = 1/dx
    xorpd   %xmm2, %xmm2           # max rate = 0
.Lloop:
    movsd   8(%rsi), %xmm3
    andpd   %xmm6, %xmm3           # |u|
    movsd   32(%rsi), %xmm4        # pressure
    mulsd   40(%rsi), %xmm4        # * gamma
    divsd   (%rsi), %xmm4          # / rho
    sqrtsd  %xmm4, %xmm4
    addsd   %xmm4, %xmm3
    mulsd   %xmm7, %xmm3
    maxsd   %xmm3, %xmm2
    addq    $56, %rsi
    decq    %rdi
    jnz     .Lloop

    xorpd   %xmm5, %xmm5
    ucomisd %xmm5, %xmm2
    jne     .Lnonzero
    jp      .Lnonzero
    movabsq $0x7fefffffffffffff, %rax
    movq    %rax, %xmm0
    ret
.Lnonzero:
    movapd  %xmm1, %xmm0
    divsd   %xmm2, %xmm0
    ret
    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 8
.Lone:
    .double 1.0
    .section .note.GNU-stack,"",@progbits
