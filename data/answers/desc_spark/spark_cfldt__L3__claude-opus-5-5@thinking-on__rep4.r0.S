    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function
# double spark_cfldt(long n, const double *q, double dx, double cfl)
# rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
spark_cfldt:
    movsd   .Lone(%rip), %xmm2
    divsd   %xmm0, %xmm2            # xmm2 = 1/dx
    xorpd   %xmm3, %xmm3            # running max rate = 0
    movsd   .Labsmask(%rip), %xmm5  # mask that clears the sign bit
.Lloop:
    movsd   40(%rsi), %xmm4         # gamma
    mulsd   32(%rsi), %xmm4         # gamma * p
    divsd   (%rsi), %xmm4           # / rho
    sqrtsd  %xmm4, %xmm4            # sound speed
    movsd   8(%rsi), %xmm6          # vx
    andpd   %xmm5, %xmm6            # |vx|
    addsd   %xmm4, %xmm6            # |vx| + cs
    mulsd   %xmm2, %xmm6            # * (1/dx)
    maxsd   %xmm6, %xmm3            # running max
    addq    $56, %rsi               # next cell (7 doubles)
    decq    %rdi
    jnz     .Lloop

    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm3
    jp      .Ldiv
    jne     .Ldiv
    movsd   .Ldblmax(%rip), %xmm0   # largest rate is zero
    ret
.Ldiv:
    movapd  %xmm1, %xmm0
    divsd   %xmm3, %xmm0            # cfl / max rate
    ret
    .size   spark_cfldt, .-spark_cfldt

    .section .rodata
    .align  16
.Labsmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.Lone:
    .quad   0x3ff0000000000000
.Ldblmax:
    .quad   0x7fefffffffffffff

    .section .note.GNU-stack,"",@progbits
