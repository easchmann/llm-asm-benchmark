# double spark_cfldt(long n, const double *q, double dx, double cfl)
# rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lone:
    .quad 0x3ff0000000000000          # 1.0
.Ldblmax:
    .quad 0x7fefffffffffffff          # DBL_MAX

    .text
    .globl spark_cfldt
    .type spark_cfldt, @function
spark_cfldt:
    movsd   .Lone(%rip), %xmm2
    divsd   %xmm0, %xmm2              # xmm2 = lambda = 1/dx
    xorpd   %xmm3, %xmm3              # xmm3 = R* = 0
    xorpd   %xmm4, %xmm4
    mulsd   %xmm1, %xmm4              # xmm4 = cfl * R*
    movapd  .Labsmask(%rip), %xmm9

    testq   %rdi, %rdi
    jle     .Ldone

.Lloop:
    movsd   40(%rsi), %xmm6           # gamma
    mulsd   32(%rsi), %xmm6           # gamma * p
    divsd   (%rsi), %xmm6             # / rho
    sqrtsd  %xmm6, %xmm6              # a
    movsd   8(%rsi), %xmm7            # u
    andpd   %xmm9, %xmm7              # |u|
    addsd   %xmm6, %xmm7              # s = |u| + a
    mulsd   %xmm2, %xmm7              # R = s * lambda
    movapd  %xmm7, %xmm8
    mulsd   %xmm1, %xmm8              # cfl * R
    ucomisd %xmm4, %xmm8
    jbe     .Lnext                    # skip unless cfl*R > cfl*R* (false on NaN)
    movapd  %xmm7, %xmm3
    movapd  %xmm8, %xmm4
.Lnext:
    addq    $56, %rsi
    decq    %rdi
    jnz     .Lloop

.Ldone:
    xorpd   %xmm5, %xmm5
    ucomisd %xmm5, %xmm3
    jne     .Lnonzero
    jp      .Lnonzero
    movsd   .Ldblmax(%rip), %xmm0
    ret
.Lnonzero:
    movapd  %xmm1, %xmm0
    divsd   %xmm3, %xmm0              # cfl / R*
    ret
    .size spark_cfldt, .-spark_cfldt

    .section .note.GNU-stack,"",@progbits
