/*
 * double spark_cfldt(long n, const double *q, double dx, double cfl)
 * System V AMD64: rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
 * Returns cfl / (max over cells of (|vx| + sqrt(gamma*p/rho)) / dx),
 * or DBL_MAX if that max rate is zero.
 */
    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function
spark_cfldt:
    testq   %rdi, %rdi
    jle     .Lzero                  /* no cells (defensive, n >= 1 promised) */
    movsd   %xmm0, %xmm2            /* xmm2 = dx */
    movsd   .Lone(%rip), %xmm3
    divsd   %xmm2, %xmm3            /* xmm3 = 1/dx */
    pxor    %xmm2, %xmm2            /* xmm2 = max rate (init 0.0) */
.Lloop:
    movsd   32(%rsi), %xmm0         /* pressure */
    mulsd   40(%rsi), %xmm0         /* gamma * p */
    divsd   (%rsi), %xmm0           /* gamma * p / rho */
    sqrtsd  %xmm0, %xmm0            /* sound speed */
    movsd   8(%rsi), %xmm4          /* x-velocity */
    andpd   .Labs(%rip), %xmm4      /* |vx| */
    addsd   %xmm4, %xmm0            /* |vx| + cs */
    mulsd   %xmm3, %xmm0            /* rate = (|vx| + cs) / dx */
    maxsd   %xmm0, %xmm2            /* running maximum */
    addq    $56, %rsi
    decq    %rdi
    jnz     .Lloop

    xorpd   %xmm0, %xmm0
    maxsd   %xmm2, %xmm0            /* xmm0 = max(0.0, maxrate), clears -0.0 */
    pxor    %xmm3, %xmm3
    ucomisd %xmm3, %xmm0
    jp      .Ldivide                /* NaN (cannot happen): divide anyway */
    jne     .Ldivide                /* nonzero rate: compute result */
.Lzero:
    movsd   .Ldblmax(%rip), %xmm0   /* zero rate: return DBL_MAX */
    ret
.Ldivide:
    movsd   %xmm1, %xmm0            /* cfl */
    divsd   %xmm2, %xmm0            /* cfl / maxrate */
.Lend:
    ret

    .size   spark_cfldt, .-spark_cfldt

    .section .rodata
    .balign 16
.Labs:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff      /* 16-byte abs mask for andpd */
.Lone:
    .double 1.0
.Ldblmax:
    .quad   0x7fefffffffffffff      /* DBL_MAX */
