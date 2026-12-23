    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function
# double spark_cfldt(long n, const double *q, double dx, double cfl)
# rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
spark_cfldt:
    # xmm2 = 1/dx
    movsd   .Lone(%rip), %xmm2
    divsd   %xmm0, %xmm2
    # xmm3 = maxrate = 0
    xorpd   %xmm3, %xmm3
    # xmm4 = abs mask
    movsd   .Labsmask(%rip), %xmm4
    testq   %rdi, %rdi
    jle     .Ldone
.Lloop:
    movsd   40(%rsi), %xmm5        # gamma
    mulsd   32(%rsi), %xmm5        # gamma * p
    divsd   (%rsi), %xmm5          # / rho
    sqrtsd  %xmm5, %xmm5           # sound speed
    movsd   8(%rsi), %xmm6         # u
    andpd   %xmm4, %xmm6           # |u|
    addsd   %xmm5, %xmm6           # |u| + c
    mulsd   %xmm2, %xmm6           # * (1/dx)
    # xmm6 = (xmm6 > xmm3) ? xmm6 : xmm3
    maxsd   %xmm3, %xmm6
    movapd  %xmm6, %xmm3
    addq    $56, %rsi
    decq    %rdi
    jnz     .Lloop
.Ldone:
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm3
    jp      .Ldiv
    jne     .Ldiv
    movsd   .Ldblmax(%rip), %xmm0
    ret
.Ldiv:
    movapd  %xmm1, %xmm0
    divsd   %xmm3, %xmm0
    ret
    .size   spark_cfldt, .-spark_cfldt

    .section .rodata
    .align  16
.Labsmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.Lone:
    .double 1.0
.Ldblmax:
    .quad   0x7fefffffffffffff

    .section .note.GNU-stack,"",@progbits
