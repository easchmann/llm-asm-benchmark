    .text
    .globl spark_cfldt
    .type spark_cfldt, @function
spark_cfldt:
    # xmm0 = dx, xmm1 = cfl
    # xmm2 = maximum rate, initially zero
    xorpd   %xmm2, %xmm2

    # xmm3 = 1.0 / dx
    movabsq $0x3ff0000000000000, %rax
    movq    %rax, %xmm3
    divsd   %xmm0, %xmm3

    # xmm6 = mask for clearing the sign bit of a double
    movabsq $0x7fffffffffffffff, %rax
    movq    %rax, %xmm6

    .p2align 4
.Lcell_loop:
    # xmm4 = abs(x-velocity)
    movsd   8(%rsi), %xmm4
    andpd   %xmm6, %xmm4

    # xmm5 = sqrt(gamma * pressure / density)
    movsd   40(%rsi), %xmm5
    mulsd   32(%rsi), %xmm5
    divsd   (%rsi), %xmm5
    sqrtsd  %xmm5, %xmm5

    # Cell rate: (abs(velocity) + sound speed) / dx
    addsd   %xmm4, %xmm5
    mulsd   %xmm3, %xmm5
    maxsd   %xmm5, %xmm2

    addq    $56, %rsi
    decq    %rdi
    jne     .Lcell_loop

    # Return DBL_MAX exactly when the maximum rate is zero.
    xorpd   %xmm4, %xmm4
    ucomisd %xmm4, %xmm2
    jne     .Ldivide
    jp      .Ldivide

    movabsq $0x7fefffffffffffff, %rax
    movq    %rax, %xmm0
    ret

.Ldivide:
    movsd   %xmm1, %xmm0
    divsd   %xmm2, %xmm0
    ret

    .size spark_cfldt, .-spark_cfldt
    .section .note.GNU-stack,"",@progbits
