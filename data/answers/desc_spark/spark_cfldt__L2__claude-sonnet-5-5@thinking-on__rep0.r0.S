    .text
    .globl spark_cfldt
    .type spark_cfldt, @function
spark_cfldt:
    # rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
    movsd   one(%rip), %xmm2
    divsd   %xmm0, %xmm2            # lambda = 1/dx
    pxor    %xmm3, %xmm3            # R*
    pxor    %xmm4, %xmm4            # cfl*R*
    movapd  absmask(%rip), %xmm8
1:
    movsd   8(%rsi), %xmm5
    andpd   %xmm8, %xmm5            # |u|
    movsd   32(%rsi), %xmm6
    mulsd   40(%rsi), %xmm6         # gamma*p
    divsd   (%rsi), %xmm6           # /rho
    sqrtsd  %xmm6, %xmm6
    addsd   %xmm6, %xmm5            # s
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

    pxor    %xmm7, %xmm7
    ucomisd %xmm7, %xmm3
    jne     3f
    jp      3f
    movabsq $0x7FEFFFFFFFFFFFFF, %rax
    movq    %rax, %xmm0
    ret
3:
    movapd  %xmm1, %xmm0
    divsd   %xmm3, %xmm0
    ret
    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 16
absmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
one:
    .double 1.0
    .section .note.GNU-stack,"",@progbits
