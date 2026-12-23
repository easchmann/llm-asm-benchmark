    .text
    .globl spark_cfldt
    .type spark_cfldt, @function
spark_cfldt:
    movapd  %xmm0, %xmm2
    movsd   .Lone(%rip), %xmm0
    divsd   %xmm2, %xmm0          # xmm0 = 1/dx
    pcmpeqd %xmm5, %xmm5
    psrlq   $1, %xmm5             # abs mask
    xorpd   %xmm3, %xmm3          # maxrate = 0
1:
    movsd   8(%rsi), %xmm2        # u
    andpd   %xmm5, %xmm2
    movsd   32(%rsi), %xmm4       # p
    mulsd   40(%rsi), %xmm4       # gamma*p
    divsd   (%rsi), %xmm4         # / rho
    sqrtsd  %xmm4, %xmm4
    addsd   %xmm4, %xmm2
    mulsd   %xmm0, %xmm2          # rate
    maxsd   %xmm2, %xmm3          # maxrate = max(maxrate, rate)
    addq    $56, %rsi
    decq    %rdi
    jnz     1b
    xorpd   %xmm4, %xmm4
    ucomisd %xmm4, %xmm3
    jp      2f
    je      3f
2:
    divsd   %xmm3, %xmm1
    movapd  %xmm1, %xmm0
    ret
3:
    movsd   .Lmax(%rip), %xmm0
    ret
    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 8
.Lone:
    .double 1.0
.Lmax:
    .quad 0x7FEFFFFFFFFFFFFF
    .section .note.GNU-stack,"",@progbits
