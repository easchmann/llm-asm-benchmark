    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function
# double spark_cfldt(long n, const double *q, double dx, double cfl)
#   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
spark_cfldt:
    movsd   .LC_one(%rip), %xmm2
    divsd   %xmm0, %xmm2            # xmm2 = 1/dx
    movsd   .LC_absmask(%rip), %xmm3 # abs mask
    xorpd   %xmm4, %xmm4            # xmm4 = maxrate = 0
    testq   %rdi, %rdi
    jle     .Ldone
.Lloop:
    movsd   40(%rsi), %xmm5         # gamma
    mulsd   32(%rsi), %xmm5         # gamma * p
    divsd   0(%rsi), %xmm5          # / rho
    sqrtsd  %xmm5, %xmm5            # sound speed
    movsd   8(%rsi), %xmm6          # u
    andpd   %xmm3, %xmm6            # |u|
    addsd   %xmm5, %xmm6            # |u| + c
    mulsd   %xmm2, %xmm6            # * (1/dx)
    maxsd   %xmm4, %xmm6            # xmm6 = (rate > max) ? rate : max
    movapd  %xmm6, %xmm4
    addq    $56, %rsi
    decq    %rdi
    jnz     .Lloop
.Ldone:
    xorpd   %xmm5, %xmm5
    ucomisd %xmm5, %xmm4
    jp      .Ldivide
    jne     .Ldivide
    movsd   .LC_dblmax(%rip), %xmm0
    ret
.Ldivide:
    movapd  %xmm1, %xmm0
    divsd   %xmm4, %xmm0            # cfl / maxrate
    ret
    .size   spark_cfldt, .-spark_cfldt

    .section .rodata
    .align  16
.LC_absmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.LC_one:
    .double 1.0
.LC_dblmax:
    .quad   0x7fefffffffffffff

    .section .note.GNU-stack,"",@progbits
