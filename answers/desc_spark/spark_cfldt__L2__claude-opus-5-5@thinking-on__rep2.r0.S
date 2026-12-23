# double spark_cfldt(long n, const double *q, double dx, double cfl)
# rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lone:
    .quad 0x3ff0000000000000
.Ldblmax:
    .quad 0x7fefffffffffffff

    .text
    .globl spark_cfldt
    .type spark_cfldt, @function
spark_cfldt:
    movsd   .Lone(%rip), %xmm2
    divsd   %xmm0, %xmm2            # lambda = 1/dx
    xorpd   %xmm3, %xmm3            # R* = 0
    xorpd   %xmm4, %xmm4            # cfl*R* = 0
    movapd  .Labsmask(%rip), %xmm8
    testq   %rdi, %rdi
    jle     .Ldone

.Lloop:
    movsd   32(%rsi), %xmm5         # p
    mulsd   40(%rsi), %xmm5         # gamma*p  (gamma*p, commutative)
    divsd   (%rsi), %xmm5           # / rho
    sqrtsd  %xmm5, %xmm5            # a
    movsd   8(%rsi), %xmm6          # u
    andpd   %xmm8, %xmm6            # |u|
    addsd   %xmm5, %xmm6            # s
    mulsd   %xmm2, %xmm6            # R = s*lambda
    movapd  %xmm6, %xmm7
    mulsd   %xmm1, %xmm7            # cfl*R
    ucomisd %xmm4, %xmm7            # cfl*R > cfl*R* ?
    jbe     .Lnext                  # not greater (or unordered)
    movapd  %xmm6, %xmm3
    movapd  %xmm7, %xmm4
.Lnext:
    addq    $56, %rsi
    decq    %rdi
    jnz     .Lloop

.Ldone:
    xorpd   %xmm5, %xmm5
    ucomisd %xmm5, %xmm3
    jp      .Ldiv
    jne     .Ldiv
    movsd   .Ldblmax(%rip), %xmm0
    ret
.Ldiv:
    movapd  %xmm1, %xmm0
    divsd   %xmm3, %xmm0            # cfl / R*
    ret
    .size spark_cfldt, .-spark_cfldt

    .section .note.GNU-stack,"",@progbits
