    .text
    .globl spark_cfldt
    .type spark_cfldt, @function
# double spark_cfldt(long n, const double *q, double dx, double cfl)
# rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
spark_cfldt:
    movsd   .Lone(%rip), %xmm2
    divsd   %xmm0, %xmm2              # xmm2 = 1/dx
    movapd  .Labsmask(%rip), %xmm7    # abs mask
    xorpd   %xmm5, %xmm5              # maxrate = 0
    testq   %rdi, %rdi
    jle     .Ldone
.Lloop:
    movsd   8(%rsi), %xmm3            # u
    andpd   %xmm7, %xmm3              # |u|
    movsd   40(%rsi), %xmm4           # gamma
    mulsd   32(%rsi), %xmm4           # gamma * p
    divsd   (%rsi), %xmm4             # / rho
    sqrtsd  %xmm4, %xmm4              # sound speed
    addsd   %xmm4, %xmm3              # |u| + cs
    mulsd   %xmm2, %xmm3              # * (1/dx)
    maxsd   %xmm3, %xmm5              # maxrate = max(maxrate, rate)
    addq    $56, %rsi
    decq    %rdi
    jnz     .Lloop
.Ldone:
    xorpd   %xmm6, %xmm6
    ucomisd %xmm6, %xmm5
    jne     .Ldiv
    jp      .Ldiv
    movsd   .Ldblmax(%rip), %xmm0
    ret
.Ldiv:
    divsd   %xmm5, %xmm1
    movapd  %xmm1, %xmm0
    ret
    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.Lone:
    .quad 0x3ff0000000000000
.Ldblmax:
    .quad 0x7fefffffffffffff

    .section .note.GNU-stack,"",@progbits
