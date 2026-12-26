    .text
    .globl spark_cfldt
    .type spark_cfldt, @function

/*
 * double spark_cfldt(long n, const double *q, double dx, double cfl)
 *   rdi = n
 *   rsi = q
 *   xmm0 = dx
 *   xmm1 = cfl
 *
 * layout per cell: [0]=rho [1]=vx [2]=vy [3]=vz [4]=p [5]=gamma [6]=eint
 */
spark_cfldt:
    /* maxrate = 0.0 */
    xorpd   %xmm2, %xmm2            /* xmm2 = running max rate */
    /* inv_dx = 1.0 / dx */
    movsd   .LC_one(%rip), %xmm3
    divsd   %xmm0, %xmm3            /* xmm3 = 1/dx */

    testq   %rdi, %rdi
    jle     .Ldone_loop

    movapd  .LC_absmask(%rip), %xmm7  /* mask to clear sign bit */

.Lloop:
    movsd   8(%rsi), %xmm4          /* vx */
    andpd   %xmm7, %xmm4            /* |vx| */
    movsd   32(%rsi), %xmm5         /* p */
    mulsd   40(%rsi), %xmm5         /* gamma * p */
    divsd   0(%rsi), %xmm5          /* gamma*p/rho */
    xorpd   %xmm6, %xmm6
    maxsd   %xmm6, %xmm5            /* guard tiny negative round-off */
    sqrtsd  %xmm5, %xmm5            /* cs */
    addsd   %xmm5, %xmm4            /* |vx| + cs */
    mulsd   %xmm3, %xmm4            /* * (1/dx) */
    maxsd   %xmm4, %xmm2            /* max */

    addq    $56, %rsi               /* 7 doubles */
    decq    %rdi
    jne     .Lloop

.Ldone_loop:
    /* if maxrate <= 0 -> return DBL_MAX */
    xorpd   %xmm0, %xmm0
    ucomisd %xmm2, %xmm0            /* compare 0.0 with maxrate */
    jae     .Lzero                  /* 0 >= maxrate (or unordered) -> DBL_MAX */

    movapd  %xmm1, %xmm0
    divsd   %xmm2, %xmm0
    ret

.Lzero:
    movsd   .LC_dblmax(%rip), %xmm0
    ret

    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 16
.LC_absmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
    .align 8
.LC_one:
    .quad   0x3ff0000000000000      /* 1.0 */
.LC_dblmax:
    .quad   0x7fefffffffffffff      /* DBL_MAX */
