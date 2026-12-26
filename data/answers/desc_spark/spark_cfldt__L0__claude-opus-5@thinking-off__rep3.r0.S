    .text
    .globl spark_cfldt
    .type spark_cfldt, @function

// double spark_cfldt(long n, const double *q, double dx, double cfl)
//   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
spark_cfldt:
    // inv = 1.0 / dx
    movsd   .LC_one(%rip), %xmm2
    divsd   %xmm0, %xmm2            // xmm2 = inv
    xorpd   %xmm3, %xmm3            // xmm3 = maxrate = 0.0
    movapd  .LC_absmask(%rip), %xmm7

    testq   %rdi, %rdi
    jle     .Ldone

.Lloop:
    movsd   8(%rsi), %xmm0          // VELX
    andpd   %xmm7, %xmm0            // |u|
    movsd   40(%rsi), %xmm4         // GAMC
    mulsd   32(%rsi), %xmm4         // GAMC * PRES
    divsd   0(%rsi), %xmm4          // / DENS
    sqrtsd  %xmm4, %xmm4
    addsd   %xmm4, %xmm0
    mulsd   %xmm2, %xmm0            // rate
    maxsd   %xmm3, %xmm0            // handles rate > maxrate
    movapd  %xmm0, %xmm3

    addq    $56, %rsi
    decq    %rdi
    jne     .Lloop

.Ldone:
    // return maxrate != 0.0 ? cfl / maxrate : DBL_MAX
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm3
    jp      .Lnonzero               // NaN -> not equal to zero
    je      .Lzero
.Lnonzero:
    movapd  %xmm1, %xmm0
    divsd   %xmm3, %xmm0
    ret
.Lzero:
    movsd   .LC_dblmax(%rip), %xmm0
    ret

    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 16
.LC_absmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
.LC_one:
    .quad 0x3ff0000000000000        // 1.0
.LC_dblmax:
    .quad 0x7fefffffffffffff        // DBL_MAX
