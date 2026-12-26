    .text
    .globl spark_cfldt
    .type spark_cfldt, @function
spark_cfldt:
    # xmm0 = dx, xmm1 = cfl
    # rdi = n, rsi = q

    movsd   .LC_one(%rip), %xmm2
    divsd   %xmm0, %xmm2          # xmm2 = inv = 1.0 / dx
    xorpd   %xmm3, %xmm3          # xmm3 = maxrate = 0.0

    .p2align 4
.Lloop:
    # u = c[VELX] < 0 ? -c[VELX] : c[VELX]
    movsd   8(%rsi), %xmm4        # c[VELX]
    xorpd   %xmm5, %xmm5          # 0.0
    ucomisd %xmm4, %xmm5          # compare 0.0 with c[VELX]
    jbe     .Lu_ready             # nonnegative or unordered
    subsd   %xmm4, %xmm5          # 0.0 - negative velocity
    movapd  %xmm5, %xmm4
.Lu_ready:

    # xmm5 = sqrt(c[GAMC] * c[PRES] / c[DENS])
    movsd   40(%rsi), %xmm5
    mulsd   32(%rsi), %xmm5
    divsd   0(%rsi), %xmm5
    sqrtsd  %xmm5, %xmm5

    # xmm4 = rate = (u + sound_speed) * inv
    addsd   %xmm5, %xmm4
    mulsd   %xmm2, %xmm4

    # Compare rate*cfl with maxrate*cfl, preserving the C operation order.
    movapd  %xmm4, %xmm5
    mulsd   %xmm1, %xmm5
    movapd  %xmm3, %xmm6
    mulsd   %xmm1, %xmm6
    ucomisd %xmm6, %xmm5
    jbe     .Lno_update           # also skips the update if unordered
    movapd  %xmm4, %xmm3          # maxrate = rate

.Lno_update:
    addq    $56, %rsi             # advance by seven doubles
    decq    %rdi
    jne     .Lloop

    # return maxrate != 0.0 ? cfl / maxrate : DBL_MAX
    xorpd   %xmm5, %xmm5
    ucomisd %xmm5, %xmm3
    jp      .Lnonzero
    je      .Lzero

.Lnonzero:
    movapd  %xmm1, %xmm0
    divsd   %xmm3, %xmm0
    ret

.Lzero:
    movsd   .LC_dbl_max(%rip), %xmm0
    ret

    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 8
.LC_one:
    .quad   0x3ff0000000000000    # 1.0
.LC_dbl_max:
    .quad   0x7fefffffffffffff    # DBL_MAX

    .section .note.GNU-stack,"",@progbits
