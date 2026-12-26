/* spark_cfldt - compute stable time-step limit from a CFL condition.
 *
 * double spark_cfldt(long n, const double *q, double dx, double cfl);
 *
 *   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl  (System V AMD64)
 *
 * For each cell (stride 7 doubles):
 *   rate = (|vx| + sqrt(gamma * pressure / density)) / dx
 * and maxrate is the maximum rate. Returns cfl / maxrate, or DBL_MAX
 * if the maximum rate is zero.
 * Since cfl is strictly positive, comparing rate against maxrate is
 * equivalent to the rate*cfl vs. maxrate*cfl comparison in the
 * reference code.
 */

    .section .rodata
    .align 16
.Labs_mask:                 /* absolute-value mask for doubles */
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.Lone:                      /* 1.0 */
    .quad 0x3ff0000000000000
    .quad 0
.Ldbl_max:                  /* DBL_MAX */
    .quad 0x7fefffffffffffff

    .text
    .globl spark_cfldt
    .type  spark_cfldt, @function
spark_cfldt:
    /* compute end pointer = q + 7*8*n */
    movq    %rdi, %rax                /* rax = n */
    leaq    (,%rax,8), %r9            /* r9 = 8*n */
    leaq    (%rsi,%r9,7), %r8         /* r8 = q + 56*n  (one past last cell) */
    movq    %rsi, %r10                /* r10 = current cell pointer */

    /* maxrate = 0.0 ; inv = 1.0 / dx */
    xorpd   %xmm2, %xmm2              /* xmm2 = maxrate = 0.0 */
    movsd   .Lone(%rip), %xmm4        /* xmm4 = 1.0 */
    divsd   %xmm0, %xmm4              /* xmm4 = 1.0 / dx */
    movapd  %xmm4, %xmm3              /* xmm3 = inv */

.Lloop:
    /* u = |c[VELX]| */
    movsd   8(%r10), %xmm0            /* xmm0 = vx */
    andpd   .Labs_mask(%rip), %xmm0   /* xmm0 = |vx| */

    /* sqrt(gamma * pres / dens) */
    movsd   32(%r10), %xmm4           /* xmm4 = pressure */
    mulsd   40(%r10), %xmm4           /* xmm4 = gamma * pressure */
    divsd   0(%r10), %xmm4            /* xmm4 = gamma * pressure / density */
    sqrtsd  %xmm4, %xmm4              /* xmm4 = sound speed */

    /* rate = (|vx| + c_s) * inv */
    addsd   %xmm4, %xmm0              /* xmm0 = |vx| + c_s */
    mulsd   %xmm3, %xmm0              /* xmm0 = rate */

    /* update the maximum rate */
    ucomisd %xmm2, %xmm0              /* compare rate with maxrate */
    jbe     .Lnotmax                  /* NaN makes the jump too: matches C */
    movapd  %xmm0, %xmm2
.Lnotmax:
    addq    $56, %r10                 /* next cell: 7 doubles = 56 bytes */
    cmpq    %r8, %r10
    jne     .Lloop

    /* return cfl / maxrate, or DBL_MAX when maxrate is zero */
    xorpd   %xmm4, %xmm4              /* xmm4 = 0.0 */
    ucomisd %xmm2, %xmm4              /* compare 0.0 with maxrate */
    jp      .Ldiv                     /* NaN maxrate: falls into the divide */
    jne     .Ldiv                     /* maxrate != 0.0 */
    movsd   .Ldbl_max(%rip), %xmm0    /* maxrate == 0.0 -> DBL_MAX */
    ret
.Ldiv:
    movapd  %xmm1, %xmm0              /* xmm0 = cfl */
    divsd   %xmm2, %xmm0              /* xmm0 = cfl / maxrate */
    ret

    .size spark_cfldt, .-spark_cfldt
