    .text
    .globl spark_cfldt
    .type spark_cfldt, @function
# double spark_cfldt(long n, const double *q, double dx, double cfl)
# rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
spark_cfldt:
    movsd   .Lone(%rip), %xmm3
    divsd   %xmm0, %xmm3            # xmm3 = 1/dx
    movapd  .Labsmask(%rip), %xmm4  # abs mask
    xorpd   %xmm2, %xmm2            # running max = 0
    testq   %rdi, %rdi
    jle     .Ldone
.Lloop:
    movsd   40(%rsi), %xmm5         # gamma
    mulsd   32(%rsi), %xmm5         # gamma * p
    divsd   (%rsi), %xmm5           # / rho
    sqrtsd  %xmm5, %xmm5            # sound speed
    movsd   8(%rsi), %xmm6          # vx
    andpd   %xmm4, %xmm6            # |vx|
    addsd   %xmm6, %xmm5
    mulsd   %xmm3, %xmm5            # * (1/dx)
    maxsd   %xmm5, %xmm2
    addq    $56, %rsi
    decq    %rdi
    jnz     .Lloop
.Ldone:
    xorpd   %xmm5, %xmm5
    ucomisd %xmm5, %xmm2
    jne     .Lnonzero
    jp      .Lnonzero
    movsd   .Ldblmax(%rip), %xmm0
    ret
.Lnonzero:
    divsd   %xmm2, %xmm1
    movapd  %xmm1, %xmm0
    ret
    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .align 8
.Lone:
    .quad 0x3ff0000000000000
.Ldblmax:
    .quad 0x7fefffffffffffff

    .section .note.GNU-stack,"",@progbits
