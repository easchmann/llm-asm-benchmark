    .text
    .p2align 4
    .globl spark_cfldt
    .type spark_cfldt, @function
spark_cfldt:
    # rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl

    movsd   .Lone(%rip), %xmm2
    divsd   %xmm0, %xmm2          # xmm2 = lambda = 1 / dx
    movapd  .Labs_mask(%rip), %xmm6

    xorpd   %xmm3, %xmm3          # R* = 0
    xorpd   %xmm7, %xmm7          # cfl * R* = 0

    .p2align 4
.Lloop:
    movsd   40(%rsi), %xmm4       # gamma
    mulsd   32(%rsi), %xmm4       # gamma * p
    divsd   (%rsi), %xmm4         # gamma * p / rho
    sqrtsd  %xmm4, %xmm4          # sound speed

    movsd   8(%rsi), %xmm5        # u
    andpd   %xmm6, %xmm5          # |u|
    addsd   %xmm4, %xmm5          # s = |u| + sound speed
    mulsd   %xmm2, %xmm5          # R_i = s * lambda

    movapd  %xmm5, %xmm4
    mulsd   %xmm1, %xmm4          # cfl * R_i

    # Update only for an ordered strict greater-than comparison.
    ucomisd %xmm7, %xmm4
    jbe     .Lno_update
    movapd  %xmm5, %xmm3          # R* = R_i
    movapd  %xmm4, %xmm7          # save cfl * R*
.Lno_update:
    addq    $56, %rsi             # seven doubles per cell
    decq    %rdi
    jnz     .Lloop

    xorpd   %xmm4, %xmm4
    ucomisd %xmm4, %xmm3
    je      .Lzero_wave_speed

    movapd  %xmm1, %xmm0
    divsd   %xmm3, %xmm0          # cfl / R*
    ret

.Lzero_wave_speed:
    movsd   .Ldbl_max(%rip), %xmm0
    ret
    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .p2align 4
.Labs_mask:
    .quad   0x7fffffffffffffff
    .quad   0
    .p2align 3
.Lone:
    .double 1.0
.Ldbl_max:
    .quad   0x7fefffffffffffff

    .section .note.GNU-stack,"",@progbits
