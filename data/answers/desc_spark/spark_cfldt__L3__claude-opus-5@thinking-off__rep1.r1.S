    .text
    .globl spark_cfldt
    .type spark_cfldt, @function

// double spark_cfldt(long n, const double *q, double dx, double cfl)
//   rdi = n
//   rsi = q
//   xmm0 = dx
//   xmm1 = cfl

spark_cfldt:
    // invdx = 1.0 / dx
    movsd   .Lone(%rip), %xmm2
    divsd   %xmm0, %xmm2          // xmm2 = 1/dx
    xorpd   %xmm3, %xmm3          // xmm3 = max rate = 0.0

.Lloop:
    movsd   8(%rsi), %xmm4        // vx
    andpd   .Labsmask(%rip), %xmm4
    movsd   40(%rsi), %xmm5       // gamma
    mulsd   32(%rsi), %xmm5       // gamma*p
    divsd   0(%rsi), %xmm5        // /rho
    sqrtsd  %xmm5, %xmm5          // sound speed
    addsd   %xmm5, %xmm4
    mulsd   %xmm2, %xmm4          // * (1/dx)
    maxsd   %xmm4, %xmm3          // running max
    addq    $56, %rsi
    decq    %rdi
    jnz     .Lloop

    // if the max rate is zero, return DBL_MAX
    xorpd   %xmm0, %xmm0
    ucomisd %xmm3, %xmm0
    jne     .Lnormal
    jp      .Lnormal
    movsd   .Ldblmax(%rip), %xmm0
    ret

.Lnormal:
    movapd  %xmm1, %xmm0
    divsd   %xmm3, %xmm0
    ret

    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.Lone:
    .double 1.0
.Ldblmax:
    .quad 0x7fefffffffffffff
