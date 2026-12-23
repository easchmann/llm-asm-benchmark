    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function
# double spark_cfldt(long n, const double *q, double dx, double cfl)
#   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
spark_cfldt:
    # invdx = 1 / dx
    movsd   .Lone(%rip), %xmm2
    divsd   %xmm0, %xmm2            # xmm2 = 1/dx
    movsd   .Labsmask(%rip), %xmm3  # abs mask
    xorpd   %xmm4, %xmm4            # maxrate = 0

    testq   %rdi, %rdi
    jle     .Ldone

.Lloop:
    movsd   32(%rsi), %xmm5         # p
    mulsd   40(%rsi), %xmm5         # gamma * p
    divsd   (%rsi), %xmm5           # / rho
    sqrtsd  %xmm5, %xmm5            # sound speed
    movsd   8(%rsi), %xmm6          # u
    andpd   %xmm3, %xmm6            # |u|
    addsd   %xmm5, %xmm6            # |u| + c
    mulsd   %xmm2, %xmm6            # rate
    # rate = (rate > maxrate) ? rate : maxrate
    maxsd   %xmm4, %xmm6
    movapd  %xmm6, %xmm4

    addq    $56, %rsi
    decq    %rdi
    jnz     .Lloop

.Ldone:
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm4
    jne     .Lnonzero
    jp      .Lnonzero
    movsd   .Ldblmax(%rip), %xmm0
    ret
.Lnonzero:
    movapd  %xmm1, %xmm0
    divsd   %xmm4, %xmm0            # cfl / maxrate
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
