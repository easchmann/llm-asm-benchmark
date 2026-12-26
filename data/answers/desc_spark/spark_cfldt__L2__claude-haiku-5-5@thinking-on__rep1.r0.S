/* spark_cfldt: CFL timestep for n cells of 7 primitive doubles each.
 *
 * double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 * Per cell i:  a2 = gamma*p/rho,  s = |u| + sqrt(a2),  R = s*(1/dx),
 * and R* is the R_i with the largest cfl*R_i, taken in order with a
 * strict comparison (first occurrence wins), starting from R* = 0.
 * Returns cfl/R* if R* != 0, otherwise DBL_MAX.
 *
 * Registers:
 *   rdi = remaining count, rsi = cell pointer
 *   xmm1 = cfl, xmm2 = lambda = 1/dx
 *   xmm3 = R*, xmm4 = cfl*R* (running best)
 *   xmm9 = |.| mask (0x7FFF...FFFF)
 */

    .text
    .globl spark_cfldt
    .type  spark_cfldt, @function

spark_cfldt:
    /* if n <= 0, nothing to scan: R* = 0 -> DBL_MAX */
    testq   %rdi, %rdi
    jle     .Lzero

    /* lambda = 1.0 / dx */
    movq    $0x3FF0000000000000, %rax
    movq    %rax, %xmm2
    divsd   %xmm0, %xmm2              /* xmm2 = 1.0 / dx */

    /* abs mask: all ones shifted right by 1 */
    pcmpeqd %xmm9, %xmm9
    psrlq   $1, %xmm9

    /* R* = 0, cfl*R* = 0 */
    pxor    %xmm3, %xmm3
    pxor    %xmm4, %xmm4

.Lloop:
    movsd   0(%rsi), %xmm5            /* rho */
    movsd   32(%rsi), %xmm6           /* p */
    movsd   40(%rsi), %xmm7           /* gamma */
    mulsd   %xmm6, %xmm7              /* gamma * p */
    divsd   %xmm5, %xmm7              /* a^2 = gamma*p / rho */
    sqrtsd  %xmm7, %xmm7              /* a */

    movsd   8(%rsi), %xmm8            /* u */
    andpd   %xmm9, %xmm8              /* |u| */
    addsd   %xmm7, %xmm8              /* s = |u| + a */
    mulsd   %xmm2, %xmm8              /* R = s * lambda */

    movapd  %xmm8, %xmm10
    mulsd   %xmm1, %xmm10             /* c = cfl * R */

    /* if c > cfl*R* (strict; false for NaN): R* = R, cfl*R* = c */
    ucomisd %xmm4, %xmm10
    jbe     .Lskip
    movapd  %xmm8, %xmm3
    movapd  %xmm10, %xmm4

.Lskip:
    addq    $56, %rsi                 /* 7 doubles per cell */
    decq    %rdi
    jnz     .Lloop

    /* R* == 0 -> DBL_MAX */
    pxor    %xmm0, %xmm0
    ucomisd %xmm0, %xmm3
    je      .Lzero

    /* result = cfl / R* */
    movapd  %xmm1, %xmm0
    divsd   %xmm3, %xmm0
    ret

.Lzero:
    movq    $0x7FEFFFFFFFFFFFFF, %rax /* DBL_MAX */
    movq    %rax, %xmm0
    ret

    .size spark_cfldt, .-spark_cfldt

    .section .note.GNU-stack,"",@progbits
