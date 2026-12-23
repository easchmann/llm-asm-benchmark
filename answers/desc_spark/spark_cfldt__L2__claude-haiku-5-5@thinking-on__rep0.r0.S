/* spark_cfldt: CFL timestep for n primitive cells (7 doubles per cell).
 *
 * Arguments (System V AMD64):
 *   rdi = n
 *   rsi = const double *q
 *   xmm0 = dx
 *   xmm1 = cfl
 * Returns in xmm0: cfl / R*  if R* != 0, else DBL_MAX.
 *
 * Per cell: a2 = (gamma*p)/rho, s = |u| + sqrt(a2), R = s*(1/dx),
 * and the running maximum is kept by comparing cfl*R_i with cfl*R*.
 */

    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function

spark_cfldt:
    movabsq $0x3ff0000000000000, %rax   /* 1.0 */
    movq    %rax, %xmm2
    divsd   %xmm0, %xmm2                /* xmm2 = lambda = 1/dx */

    movabsq $0x7fffffffffffffff, %rax   /* absolute-value mask */
    movq    %rax, %xmm15

    xorpd   %xmm3, %xmm3                /* xmm3 = R*  = 0 */
    xorpd   %xmm4, %xmm4                /* xmm4 = cfl*R* = 0 */

    xorl    %ecx, %ecx                  /* i = 0 */
    testq   %rdi, %rdi
    jle     .Lfinal
    movq    %rsi, %rdx                  /* rdx -> cell i (56 bytes per cell) */

.Lloop:
    movsd   8(%rdx), %xmm5              /* u */
    andpd   %xmm15, %xmm5               /* |u| */

    movsd   32(%rdx), %xmm6             /* p */
    mulsd   40(%rdx), %xmm6             /* gamma * p */
    divsd   (%rdx), %xmm6               /* a^2 = gamma*p / rho */
    sqrtsd  %xmm6, %xmm6                /* a */

    addsd   %xmm6, %xmm5                /* s = |u| + a */
    mulsd   %xmm2, %xmm5                /* R_i = s * lambda */

    movapd  %xmm5, %xmm6
    mulsd   %xmm1, %xmm6                /* cfl*R_i */

    ucomisd %xmm4, %xmm6                /* cfl*R_i vs cfl*R* */
    jbe     .Lskip                      /* update only if strictly greater */
    movapd  %xmm5, %xmm3                /* R* = R_i */
    movapd  %xmm6, %xmm4                /* cfl*R* = cfl*R_i */
.Lskip:
    addq    $56, %rdx
    addq    $1, %rcx
    cmpq    %rdi, %rcx
    jb      .Lloop

.Lfinal:
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm3                /* R* == 0 ? */
    je      .Lmax

    movapd  %xmm1, %xmm0
    divsd   %xmm3, %xmm0                /* cfl / R* */
    ret

.Lmax:
    movabsq $0x7fefffffffffffff, %rax   /* DBL_MAX */
    movq    %rax, %xmm0
    ret

    .size   spark_cfldt, .-spark_cfldt

    .section .note.GNU-stack,"",@progbits
