/* spark_cfldt: compute largest stable timestep
 *
 * double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 *   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl;  result in xmm0
 *
 * Cell layout (7 doubles, 56 bytes stride):
 *   +0 density, +8 x-velocity, +16 y-vel, +24 z-vel, +32 pressure,
 *   +40 gamma, +48 internal energy (unused here)
 */
    .text
    .p2align    4
    .globl      spark_cfldt
    .type       spark_cfldt, @function
spark_cfldt:
    xorpd       %xmm2, %xmm2            /* best sum (|u| + cs) = 0.0   */
    movabsq     $0x8000000000000000, %rax
    movq        %rax, %xmm7             /* sign-bit mask for fabs       */
    testq       %rdi, %rdi
    jle         .Lfinish

    .p2align    4
.Lloop:
    movsd       32(%rsi), %xmm5         /* xmm5 = pressure              */
    mulsd       40(%rsi), %xmm5         /* xmm5 = gamma * pressure      */
    divsd       0(%rsi), %xmm5          /* xmm5 = gamma*p / density     */
    sqrtsd      %xmm5, %xmm5            /* xmm5 = sound speed cs        */

    movsd       8(%rsi), %xmm4          /* xmm4 = x-velocity u          */
    movaps      %xmm7, %xmm6
    andnpd      %xmm4, %xmm6            /* xmm6 = |u|                   */
    addsd       %xmm6, %xmm5            /* xmm5 = |u| + cs              */

    maxsd       %xmm5, %xmm2            /* keep largest sum so far      */

    addq        $56, %rsi               /* next cell (7 doubles)        */
    decq        %rdi
    jnz         .Lloop

.Lfinish:
    /* largest rate = best/dx (division by positive dx is monotone) */
    divsd       %xmm0, %xmm2            /* xmm2 = max rate              */
    xorpd       %xmm3, %xmm3
    ucomisd     %xmm3, %xmm2            /* max rate == 0.0 ?            */
    je          .Lmaxdouble
    movaps      %xmm1, %xmm0            /* xmm0 = cfl                   */
    divsd       %xmm2, %xmm0            /* xmm0 = cfl / max rate        */
    ret

.Lmaxdouble:
    movabsq     $0x7fefffffffffffff, %rax   /* DBL_MAX bit pattern      */
    movq        %rax, %xmm0
    ret
    .size       spark_cfldt, .-spark_cfldt

    .section    .note.GNU-stack,"",@progbits
