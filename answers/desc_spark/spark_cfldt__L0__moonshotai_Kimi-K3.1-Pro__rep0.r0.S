    .text
    .globl spark_cfldt
    .type spark_cfldt, @function
spark_cfldt:
    # xmm2 = 1.0 / dx
    movsd   .L_one(%rip), %xmm2
    divsd   %xmm0, %xmm2

    # xmm0 = maxrate = 0.0; xmm1 remains cfl
    xorpd   %xmm0, %xmm0

    .p2align 4
.L_loop:
    # xmm3 = abs(c[VELX])
    movsd   8(%rsi), %xmm3
    andpd   .L_abs_mask(%rip), %xmm3

    # xmm4 = sqrt(c[GAMC] * c[PRES] / c[DENS])
    movsd   40(%rsi), %xmm4
    mulsd   32(%rsi), %xmm4
    divsd   0(%rsi), %xmm4
    sqrtsd  %xmm4, %xmm4

    # xmm4 = rate = (u + sound_speed) * inv
    addsd   %xmm3, %xmm4
    mulsd   %xmm2, %xmm4

    # Compare rate * cfl with maxrate * cfl, in that order.
    movapd  %xmm4, %xmm3
    mulsd   %xmm1, %xmm3
    movapd  %xmm0, %xmm5
    mulsd   %xmm1, %xmm5
    ucomisd %xmm5, %xmm3
    jbe     .L_no_update             # Also handles an unordered comparison.

    movsd   %xmm4, %xmm0

.L_no_update:
    addq    $56, %rsi                # Seven doubles per cell.
    decq    %rdi
    jnz     .L_loop

    # Return cfl / maxrate unless maxrate compares equal to zero.
    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm0
    jp      .L_divide                # NaN != 0.0
    je      .L_zero_rate

.L_divide:
    divsd   %xmm0, %xmm1
    movapd  %xmm1, %xmm0
    ret

.L_zero_rate:
    movsd   .L_dbl_max(%rip), %xmm0
    ret

    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .p2align 3
.L_one:
    .quad   0x3ff0000000000000
.L_dbl_max:
    .quad   0x7fefffffffffffff

    .p2align 4
.L_abs_mask:
    .quad   0x7fffffffffffffff
    .quad   0

    .section .note.GNU-stack,"",@progbits
