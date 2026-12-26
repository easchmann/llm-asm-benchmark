    .text
    .globl spark_cfldt
    .type spark_cfldt, @function
spark_cfldt:
    # xmm0 = dx, xmm1 = cfl
    # xmm2 accumulates the maximum rate.
    xorpd   %xmm2, %xmm2

    # Mask for clearing the sign bit of a double.
    movabsq $0x7fffffffffffffff, %rax
    movq    %rax, %xmm3

.Lcell_loop:
    # xmm5 = abs(x-velocity)
    movsd   8(%rsi), %xmm5
    andpd   %xmm3, %xmm5

    # xmm4 = sqrt(gamma * pressure / density)
    movsd   32(%rsi), %xmm4
    mulsd   40(%rsi), %xmm4
    divsd   0(%rsi), %xmm4
    sqrtsd  %xmm4, %xmm4

    # Rate for this cell: (abs(u) + sound_speed) / dx.
    addsd   %xmm5, %xmm4
    divsd   %xmm0, %xmm4
    maxsd   %xmm4, %xmm2

    addq    $56, %rsi
    decq    %rdi
    jnz     .Lcell_loop

    # A zero maximum rate means an unlimited timestep.
    xorpd   %xmm4, %xmm4
    ucomisd %xmm4, %xmm2
    je      .Lzero_rate

    movapd  %xmm1, %xmm0
    divsd   %xmm2, %xmm0
    ret

.Lzero_rate:
    movabsq $0x7fefffffffffffff, %rax   # DBL_MAX
    movq    %rax, %xmm0
    ret

    .size spark_cfldt, .-spark_cfldt
    .section .note.GNU-stack,"",@progbits
