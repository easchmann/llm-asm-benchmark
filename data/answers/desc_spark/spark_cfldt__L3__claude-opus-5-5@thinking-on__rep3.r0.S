    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function
# double spark_cfldt(long n, const double *q, double dx, double cfl)
# rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
spark_cfldt:
    movsd   .Lone(%rip), %xmm2
    divsd   %xmm0, %xmm2            # xmm2 = 1/dx
    movapd  .Labsmask(%rip), %xmm5  # mask that clears the sign bit
    xorpd   %xmm3, %xmm3            # running maximum rate
    testq   %rdi, %rdi
    jle     .Ldone
.Lloop:
    movsd   40(%rsi), %xmm4         # gamma
    mulsd   32(%rsi), %xmm4         # gamma * p
    divsd   (%rsi), %xmm4           # gamma * p / rho
    sqrtsd  %xmm4, %xmm4            # sound speed
    movsd   8(%rsi), %xmm6          # x-velocity
    andpd   %xmm5, %xmm6            # |u|
    addsd   %xmm4, %xmm6            # |u| + sound speed
    mulsd   %xmm2, %xmm6            # times 1/dx
    maxsd   %xmm6, %xmm3            # keep the larger rate
    addq    $56, %rsi
    decq    %rdi
    jnz     .Lloop
.Ldone:
    xorpd   %xmm4, %xmm4
    ucomisd %xmm4, %xmm3
    jne     .Lnonzero
    jp      .Lnonzero
    movsd   .Ldblmax(%rip), %xmm0   # largest rate is zero
    ret
.Lnonzero:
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
    .double 1.0
.Ldblmax:
    .quad   0x7fefffffffffffff
    .section .note.GNU-stack,"",@progbits
