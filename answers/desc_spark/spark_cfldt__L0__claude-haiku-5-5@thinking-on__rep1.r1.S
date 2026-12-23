/* spark_cfldt: maximum wave speed over n cells, returns cfl / maxrate.
 *
 * double spark_cfldt(long n, const double *q, double dx, double cfl)
 *   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
 *
 * Register use in the loop:
 *   rsi = pointer to current cell (advances 56 bytes per cell)
 *   rdi = remaining cell count
 *   xmm1 = cfl
 *   xmm2 = inv = 1.0/dx
 *   xmm3 = maxrate
 *   xmm4 = maxrate*cfl (kept so the comparison matches the reference)
 *   xmm5 = absolute-value mask
 */

        .section .rodata
        .p2align 3
.Lone:
        .double 1.0

        .p2align 4
.Labsmask:
        .quad 0x7FFFFFFFFFFFFFFF
        .quad 0x7FFFFFFFFFFFFFFF

        .text
        .globl spark_cfldt
        .type  spark_cfldt, @function

spark_cfldt:
        /* inv = 1.0 / dx */
        movsd   .Lone(%rip), %xmm2
        divsd   %xmm0, %xmm2

        xorpd   %xmm3, %xmm3            /* maxrate = 0.0 */
        xorpd   %xmm4, %xmm4            /* maxrate * cfl = 0.0 */
        movapd  .Labsmask(%rip), %xmm5

        testq   %rdi, %rdi
        jle     .Lfinal                 /* no cells: maxrate stays 0 */

.Lloop:
        /* u = |VELX| */
        movsd   8(%rsi), %xmm6
        andpd   %xmm5, %xmm6

        /* s = sqrt(GAMC * PRES / DENS) */
        movsd   40(%rsi), %xmm7         /* gamma */
        mulsd   32(%rsi), %xmm7         /* gamma * p */
        divsd   0(%rsi), %xmm7          /* / rho */
        sqrtsd  %xmm7, %xmm7

        /* rate = (u + s) * inv */
        addsd   %xmm6, %xmm7
        mulsd   %xmm2, %xmm7

        /* t = rate * cfl; update if t > maxrate * cfl */
        movapd  %xmm7, %xmm8
        mulsd   %xmm1, %xmm8
        comisd  %xmm4, %xmm8            /* flags from xmm8 vs xmm4 */
        jbe     .Lskip                  /* not greater, or unordered (NaN) */

        movapd  %xmm7, %xmm3            /* maxrate = rate */
        movapd  %xmm8, %xmm4            /* maxrate * cfl = t */

.Lskip:
        addq    $56, %rsi
        decq    %rdi
        jnz     .Lloop

.Lfinal:
        /* if maxrate != 0.0 return cfl / maxrate, else DBL_MAX */
        xorpd   %xmm9, %xmm9
        ucomisd %xmm9, %xmm3
        jp      .Lcompute               /* unordered: treat as nonzero */
        je      .Lmax                   /* equal to zero */

.Lcompute:
        movapd  %xmm1, %xmm0
        divsd   %xmm3, %xmm0
        ret

.Lmax:
        movabsq $0x7FEFFFFFFFFFFFFF, %rax   /* DBL_MAX */
        movq    %rax, %xmm0
        ret

        .size   spark_cfldt, .-spark_cfldt

        .section .note.GNU-stack,"",@progbits
