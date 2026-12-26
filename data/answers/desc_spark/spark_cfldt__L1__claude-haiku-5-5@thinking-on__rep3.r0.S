/* spark_cfldt: CFL-limited time step for n primitive cells (7 doubles per cell).
 * double spark_cfldt(long n, const double *q, double dx, double cfl)
 *   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl; result in xmm0.
 * Uses scalar SSE2 only; no calls are made. */

        .text
        .globl  spark_cfldt
        .type   spark_cfldt, @function

spark_cfldt:
        /* xmm2 = 1.0 / dx (computed once) */
        movabsq $0x3FF0000000000000, %rax     /* 1.0 */
        movq    %rax, %xmm2
        divsd   %xmm0, %xmm2                  /* xmm2 = 1/dx */

        /* xmm4 = |x| mask */
        movabsq $0x7FFFFFFFFFFFFFFF, %rax
        movq    %rax, %xmm4

        xorpd   %xmm3, %xmm3                  /* maxrate = 0 */

        testq   %rdi, %rdi
        jle     .Lcheck_max                   /* n <= 0: treat as maxrate = 0 */

        movq    %rdi, %rdx                    /* remaining cell count */

.Lloop:
        movsd   8(%rsi), %xmm5                /* u */
        andpd   %xmm4, %xmm5                  /* |u| */

        movsd   32(%rsi), %xmm6               /* p (index 4) */
        movsd   40(%rsi), %xmm7               /* gamma (index 5) */
        mulsd   %xmm6, %xmm7                  /* gamma * p */
        movsd   (%rsi), %xmm8                 /* rho (index 0) */
        divsd   %xmm8, %xmm7                  /* gamma * p / rho */
        sqrtsd  %xmm7, %xmm7                  /* sound speed */

        addsd   %xmm5, %xmm7                  /* |u| + c */
        mulsd   %xmm2, %xmm7                  /* rate = (...) * (1/dx) */

        /* if (rate > maxrate) maxrate = rate; */
        maxsd   %xmm3, %xmm7                  /* xmm7 = xmm7 > xmm3 ? xmm7 : xmm3 */
        movapd  %xmm7, %xmm3

        addq    $56, %rsi                     /* next cell: 7 * 8 bytes */
        decq    %rdx
        jnz     .Lloop

.Lcheck_max:
        xorpd   %xmm9, %xmm9
        ucomisd %xmm9, %xmm3                  /* compare maxrate with 0 */
        jp      .Lnonzero                     /* unordered (NaN): treat as nonzero */
        je      .Lis_zero

.Lnonzero:
        movapd  %xmm1, %xmm0                  /* cfl / maxrate */
        divsd   %xmm3, %xmm0
        ret

.Lis_zero:
        movabsq $0x7FEFFFFFFFFFFFFF, %rax     /* DBL_MAX */
        movq    %rax, %xmm0
        ret

        .size   spark_cfldt, .-spark_cfldt

        .section .note.GNU-stack,"",@progbits
