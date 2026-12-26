    .section .rodata
    .p2align 4
.L_abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.L_one:
    .double 1.0
.L_dbl_max:
    .quad 0x7fefffffffffffff

    .text
    .globl spark_cfldt
    .type spark_cfldt, @function
spark_cfldt:
    # xmm0 = dx, xmm1 = cfl
    # xmm2 = lambda = 1 / dx
    movsd   .L_one(%rip), %xmm2
    divsd   %xmm0, %xmm2

    # xmm3 = R*, xmm4 = cfl * R*
    xorpd   %xmm3, %xmm3
    xorpd   %xmm4, %xmm4

.L_cell_loop:
    # a^2 = gamma * pressure / density
    movsd   0(%rsi), %xmm5          # density
    movsd   32(%rsi), %xmm6         # pressure
    mulsd   40(%rsi), %xmm6         # gamma * pressure
    divsd   %xmm5, %xmm6
    sqrtsd  %xmm6, %xmm6            # sqrt(a^2)

    # s = |u| + sqrt(a^2)
    movsd   8(%rsi), %xmm5
    andpd   .L_abs_mask(%rip), %xmm5
    addsd   %xmm6, %xmm5

    # R_i = s * lambda
    mulsd   %xmm2, %xmm5

    # Compare cfl * R_i with cfl * R*.
    movapd  %xmm1, %xmm6
    mulsd   %xmm5, %xmm6
    comisd  %xmm4, %xmm6
    jbe     .L_no_update            # Also skips an unordered comparison.

    movsd   %xmm5, %xmm3
    movsd   %xmm6, %xmm4

.L_no_update:
    addq    $56, %rsi               # Seven doubles per cell.
    decq    %rdi
    jne     .L_cell_loop

    # Return DBL_MAX when R* is zero, otherwise cfl / R*.
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm3
    je      .L_zero_result

    movapd  %xmm1, %xmm0
    divsd   %xmm3, %xmm0
    ret

.L_zero_result:
    movsd   .L_dbl_max(%rip), %xmm0
    ret

    .size spark_cfldt, .-spark_cfldt
    .section .note.GNU-stack,"",@progbits
