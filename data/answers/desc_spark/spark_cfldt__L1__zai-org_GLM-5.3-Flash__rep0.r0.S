/* spark_cfldt - compute maximum CFL-admissible time step factor
 *
 * double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 * q: n cells, 7 doubles per cell:
 *   [0] rho, [1] u (x-velocity), [2] v, [3] w, [4] p, [5] gamma, [6] e
 *
 * Computes max over cells of (|u| + sqrt(gamma*p/rho)) / dx and
 * returns cfl / maxrate, or DBL_MAX if maxrate == 0.
 */

    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function

/* Register usage:
 *   %rdi = n             (loop counter in %rcx)
 *   %rsi = q             (cell pointer in %rax)
 *   %xmm0 = dx           (also final return value)
 *   %xmm1 = cfl
 *   %xmm2 = |u|
 *   %xmm3 = scratch (rate numerator)
 *   %xmm4 = scratch
 *   %xmm5 = 0.0 constant
 *   %xmm6 = running maximum of (|u| + cs)
 */
spark_cfldt:
    pxor    %xmm5, %xmm5              /* zero constant */
    pxor    %xmm6, %xmm6              /* maxrate-numerator max = 0.0 */
    movq    %rsi, %rax                /* q pointer */
    movq    %rdi, %rcx                /* n */
    testq   %rcx, %rcx
    je      .Ldone

.Lloop:
    movsd   8(%rax), %xmm2            /* u */
    andpd   .LCabs(%rip), %xmm2       /* |u| */
    movsd   32(%rax), %xmm3           /* p */
    mulsd   40(%rax), %xmm3           /* gamma * p */
    divsd   (%rax), %xmm3             /* gamma * p / rho */
    sqrtsd  %xmm3, %xmm3              /* sound speed */
    addsd   %xmm2, %xmm3              /* |u| + cs */
    maxsd   %xmm3, %xmm6              /* running max */
    addq    $56, %rax                 /* next cell (7 doubles) */
    decq    %rcx
    jne     .Lloop

.Ldone:
    divsd   %xmm0, %xmm6              /* maxrate = max / dx */
    pxor    %xmm3, %xmm3
    ucomisd %xmm3, %xmm6
    jne     .Ldiv                     /* maxrate != 0 (also covers NaN) */

    /* maxrate == 0 -> return DBL_MAX */
    movsd   .LCdmax(%rip), %xmm0
    ret

.Ldiv:
    movsd   %xmm1, %xmm0              /* cfl */
    divsd   %xmm6, %xmm0              /* cfl / maxrate */
    ret

    .size   spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 16
.LCabs:
    .quad   0x7fffffffffffffff        /* |x| mask (duplicated for andpd) */
    .quad   0x7fffffffffffffff
.LCdmax:
    .quad   0x7fefffffffffffff        /* DBL_MAX */
