    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function
# double spark_cfldt(long n, const double *q, double dx, double cfl)
# rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
spark_cfldt:
    movsd   .LC_one(%rip), %xmm3
    divsd   %xmm0, %xmm3            # xmm3 = 1/dx
    movsd   .LC_absmask(%rip), %xmm4
    xorpd   %xmm2, %xmm2            # xmm2 = maxrate = 0
    testq   %rdi, %rdi
    jle     .Ldone
.Lloop:
    movsd   40(%rsi), %xmm5         # gamma
    mulsd   32(%rsi), %xmm5         # gamma * p
    divsd   0(%rsi), %xmm5          # / rho
    sqrtsd  %xmm5, %xmm5            # sound speed
    movsd   8(%rsi), %xmm6          # u
    andpd   %xmm4, %xmm6            # |u|
    addsd   %xmm5, %xmm6            # |u| + c
    mulsd   %xmm3, %xmm6            # * (1/dx)
    # rate = (rate > max) ? rate : max
    maxsd   %xmm2, %xmm6
    movapd  %xmm6, %xmm2
    addq    $56, %rsi
    decq    %rdi
    jnz     .Lloop
.Ldone:
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm2
    jne     .Ldivide
    jp      .Ldivide
    movsd   .LC_dblmax(%rip), %xmm0
    ret
.Ldivide:
    movapd  %xmm1, %xmm0
    divsd   %xmm2, %xmm0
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
