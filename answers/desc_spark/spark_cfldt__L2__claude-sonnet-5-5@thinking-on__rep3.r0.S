    .text
    .globl spark_cfldt
    .type spark_cfldt, @function
spark_cfldt:
    movl    $1, %eax
    cvtsi2sdl %eax, %xmm2
    divsd   %xmm0, %xmm2            # lambda = 1/dx
    xorpd   %xmm3, %xmm3            # R*
    xorpd   %xmm4, %xmm4            # cfl*R*
    pcmpeqd %xmm7, %xmm7
    psrlq   $1, %xmm7               # abs mask
1:
    movsd   32(%rsi), %xmm5
    mulsd   40(%rsi), %xmm5
    divsd   (%rsi), %xmm5
    sqrtsd  %xmm5, %xmm5
    movsd   8(%rsi), %xmm6
    andpd   %xmm7, %xmm6
    addsd   %xmm6, %xmm5
    mulsd   %xmm2, %xmm5            # R_i
    movapd  %xmm5, %xmm6
    mulsd   %xmm1, %xmm6            # cfl*R_i
    ucomisd %xmm4, %xmm6
    jbe     2f
    movapd  %xmm5, %xmm3
    movapd  %xmm6, %xmm4
2:
    addq    $56, %rsi
    decq    %rdi
    jnz     1b

    xorpd   %xmm5, %xmm5
    ucomisd %xmm5, %xmm3
    jne     3f
    jp      3f
    movabsq $0x7fefffffffffffff, %rax
    movq    %rax, %xmm0
    ret
3:
    movapd  %xmm1, %xmm0
    divsd   %xmm3, %xmm0
    ret
    .size spark_cfldt, .-spark_cfldt
    .section .note.GNU-stack,"",@progbits
