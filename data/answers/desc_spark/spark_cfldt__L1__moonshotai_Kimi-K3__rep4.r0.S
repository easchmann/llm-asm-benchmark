/* double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 * System V ABI:
 *   rdi  = n    (long, >= 1)
 *   rsi  = q    (7 doubles per cell: rho, u, v, w, p, gamma, e)
 *   xmm0 = dx
 *   xmm1 = cfl
 *   result returned in xmm0
 */
    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function
spark_cfldt:
    movsd   .Lone(%rip), %xmm2        /* 1.0                */
    divsd   %xmm0, %xmm2              /* xmm2 = 1/dx        */
    xorpd   %xmm3, %xmm3              /* xmm3 = maxrate = 0 */
    movdqa  .Labsmask(%rip), %xmm7    /* mask for |x|       */

    testq   %rdi, %rdi
    jle     .Ldone

    .p2align 4
.Lloop:
    movsd    8(%rsi), %xmm5           /* u = q[7i+1]          */
    andpd   %xmm7, %xmm5              /* |u|                  */
    movsd   32(%rsi), %xmm6           /* p = q[7i+4]          */
    mulsd   40(%rsi), %xmm6           /* gamma*p, gamma=q[7i+5] */
    divsd    0(%rsi), %xmm6           /* gamma*p/rho          */
    sqrtsd  %xmm6, %xmm6              /* c = sqrt(gamma*p/rho) */
    addsd   %xmm6, %xmm5              /* |u| + c              */
    mulsd   %xmm2, %xmm5              /* rate = (|u|+c)*(1/dx) */
    maxsd   %xmm5, %xmm3              /* maxrate = max(maxrate, rate) */

    addq    $56, %rsi                 /* advance one cell (7*8 bytes) */
    decq    %rdi
    jnz     .Lloop

.Ldone:
    /* return (maxrate != 0) ? cfl/maxrate : DBL_MAX */
    xorpd   %xmm4, %xmm4
    ucomisd %xmm4, %xmm3              /* compare maxrate vs 0.0 */
    jne     .Ldivide
    jp      .Ldivide                  /* unordered (NaN): != 0   */
    movsd   .Ldblmax(%rip), %xmm0
    ret
.Ldivide:
    movapd  %xmm1, %xmm0
    divsd   %xmm3, %xmm0              /* cfl / maxrate */
    ret
    .size   spark_cfldt, .-spark_cfldt

    .section .rodata
    .p2align 4
.Labsmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
    .p2align 3
.Lone:
    .double 1.0
.Ldblmax:                             /* DBL_MAX = 1.7976931348623157e+308 */
    .quad   0x7fefffffffffffff

    .section .note.GNU-stack,"",@progbits
