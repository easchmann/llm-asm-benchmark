    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function
# double spark_cfldt(long n, const double *q, double dx, double cfl)
#   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
spark_cfldt:
    movsd   .LONE(%rip), %xmm2
    divsd   %xmm0, %xmm2            # xmm2 = inv = 1/dx
    xorpd   %xmm3, %xmm3            # xmm3 = maxrate = 0
    movapd  .LABSMASK(%rip), %xmm8  # abs mask
    testq   %rdi, %rdi
    jle     .Ldone

.Lloop:
    movsd   8(%rsi), %xmm4          # velx
    andpd   %xmm8, %xmm4            # |velx|
    movsd   40(%rsi), %xmm5         # gamc
    mulsd   32(%rsi), %xmm5         # gamc*pres
    divsd   0(%rsi), %xmm5          # /dens
    sqrtsd  %xmm5, %xmm5
    addsd   %xmm5, %xmm4            # u + cs
    mulsd   %xmm2, %xmm4            # rate

    movapd  %xmm4, %xmm6
    mulsd   %xmm1, %xmm6            # rate*cfl
    movapd  %xmm3, %xmm7
    mulsd   %xmm1, %xmm7            # maxrate*cfl
    ucomisd %xmm7, %xmm6
    jbe     .Lnext                  # not (rate*cfl > maxrate*cfl), incl. unordered
    movapd  %xmm4, %xmm3
.Lnext:
    addq    $56, %rsi
    decq    %rdi
    jnz     .Lloop

.Ldone:
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm3
    jp      .Ldiv
    jne     .Ldiv
    movsd   .LDBLMAX(%rip), %xmm0
    ret
.Ldiv:
    movapd  %xmm1, %xmm0
    divsd   %xmm3, %xmm0
    ret
    .size   spark_cfldt, .-spark_cfldt

    .section .rodata
    .align  16
.LABSMASK:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
    .align  8
.LONE:
    .quad   0x3ff0000000000000
.LDBLMAX:
    .quad   0x7fefffffffffffff

    .section .note.GNU-stack,"",@progbits
