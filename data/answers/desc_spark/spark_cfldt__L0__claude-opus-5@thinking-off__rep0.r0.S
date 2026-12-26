    .text
    .globl spark_cfldt
    .type spark_cfldt, @function

/* double spark_cfldt(long n, const double *q, double dx, double cfl)
   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl                         */

spark_cfldt:
    /* inv = 1.0 / dx  -> xmm2 */
    movsd   .Lone(%rip), %xmm2
    divsd   %xmm0, %xmm2

    xorpd   %xmm3, %xmm3            /* maxrate = 0.0 */
    movsd   .Labsmask(%rip), %xmm4  /* 0x7fffffffffffffff */

    /* n >= 1 per contract, but guard anyway */
    testq   %rdi, %rdi
    jle     .Ldone

.Lloop:
    /* c[DENS]=0, VELX=1, PRES=4, GAMC=5 */
    movsd   40(%rsi), %xmm5         /* gamc */
    mulsd   32(%rsi), %xmm5         /* gamc*pres */
    divsd   0(%rsi), %xmm5          /* /dens */
    sqrtsd  %xmm5, %xmm5
    movsd   8(%rsi), %xmm6          /* velx */
    andpd   %xmm4, %xmm6            /* |velx| */
    addsd   %xmm6, %xmm5
    mulsd   %xmm2, %xmm5            /* rate */

    /* if (rate*cfl > maxrate*cfl) maxrate = rate;
       cfl > 0, so equivalent to rate > maxrate                    */
    movapd  %xmm5, %xmm7
    mulsd   %xmm1, %xmm7
    movapd  %xmm3, %xmm8
    mulsd   %xmm1, %xmm8
    comisd  %xmm8, %xmm7
    jbe     .Lnext
    movapd  %xmm5, %xmm3

.Lnext:
    addq    $56, %rsi
    decq    %rdi
    jne     .Lloop

.Ldone:
    /* return maxrate != 0.0 ? cfl / maxrate : DBL_MAX */
    xorpd   %xmm0, %xmm0
    ucomisd %xmm3, %xmm0
    jp      .Lgood                  /* NaN -> != 0.0 */
    je      .Lmax

.Lgood:
    movapd  %xmm1, %xmm0
    divsd   %xmm3, %xmm0
    ret

.Lmax:
    movsd   .Ldblmax(%rip), %xmm0
    ret

    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 8
.Lone:
    .quad   0x3ff0000000000000      /* 1.0 */
.Labsmask:
    .quad   0x7fffffffffffffff
.Ldblmax:
    .quad   0x7fefffffffffffff      /* DBL_MAX */

    .section .note.GNU-stack,"",@progbits
