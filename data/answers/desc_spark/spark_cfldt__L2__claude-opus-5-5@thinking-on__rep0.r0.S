    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function
# double spark_cfldt(long n, const double *q, double dx, double cfl)
#   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
spark_cfldt:
    # lambda = 1/dx
    movsd   .Lone(%rip), %xmm2
    divsd   %xmm0, %xmm2            # xmm2 = lambda

    xorpd   %xmm3, %xmm3            # R* = 0
    xorpd   %xmm4, %xmm4            # cfl*R* = 0
    movsd   .Labsmask(%rip), %xmm8  # sign-clear mask

    testq   %rdi, %rdi
    jle     .Ldone

.Lloop:
    movsd   40(%rsi), %xmm5         # gamma
    mulsd   32(%rsi), %xmm5         # gamma * p
    divsd   (%rsi), %xmm5           # / rho   -> a^2
    sqrtsd  %xmm5, %xmm5            # a
    movsd   8(%rsi), %xmm6          # u
    andpd   %xmm8, %xmm6            # |u|
    addsd   %xmm5, %xmm6            # s = |u| + a
    mulsd   %xmm2, %xmm6            # R_i = s * lambda
    movapd  %xmm6, %xmm7
    mulsd   %xmm1, %xmm7            # cfl * R_i
    ucomisd %xmm4, %xmm7            # cfl*R_i > cfl*R* ?
    jbe     .Lskip                  # not greater (or unordered)
    movapd  %xmm6, %xmm3            # R* = R_i
    movapd  %xmm7, %xmm4            # cfl*R*
.Lskip:
    addq    $56, %rsi
    decq    %rdi
    jnz     .Lloop

.Ldone:
    xorpd   %xmm5, %xmm5
    ucomisd %xmm5, %xmm3
    jp      .Ldivide
    jne     .Ldivide
    movsd   .Ldblmax(%rip), %xmm0
    ret
.Ldivide:
    movapd  %xmm1, %xmm0
    divsd   %xmm3, %xmm0            # cfl / R*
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
