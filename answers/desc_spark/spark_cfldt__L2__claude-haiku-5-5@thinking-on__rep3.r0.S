/* double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 * SysV AMD64 ABI:
 *   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
 * Returns the result in xmm0.
 *
 * Per cell i (7 doubles: rho, u, v, w, p, gamma, e):
 *   a2 = (gamma*p)/rho
 *   s  = |u| + sqrt(a2)
 *   R  = s * (1/dx)
 *   CR = cfl * R
 *   if CR > cfl*R*  then R* = R   (strict, so the first maximal cell wins)
 * Result: cfl / R* if R* != 0, else DBL_MAX.
 */

    .section .rodata
    .p2align 3
.LC_one:
    .double 1.0

    .text
    .globl spark_cfldt
    .type  spark_cfldt, @function

spark_cfldt:
    /* lambda = 1/dx */
    movsd   .LC_one(%rip), %xmm2
    divsd   %xmm0, %xmm2            /* xmm2 = lambda */

    xorpd   %xmm3, %xmm3            /* xmm3 = R*  = 0 */
    xorpd   %xmm4, %xmm4            /* xmm4 = cfl*R* = 0 */

    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %rcx              /* loop counter */
    movq    %rsi, %rdx              /* cell pointer */

.Lloop:
    movsd   (%rdx), %xmm8           /* rho   */
    movsd   8(%rdx), %xmm5          /* u     */
    movsd   32(%rdx), %xmm6         /* p     */
    movsd   40(%rdx), %xmm7         /* gamma */

    mulsd   %xmm6, %xmm7            /* gamma*p */
    divsd   %xmm8, %xmm7            /* a2 = gamma*p/rho */
    sqrtsd  %xmm7, %xmm7            /* sqrt(a2) */

    /* |u| by clearing the sign bit */
    movq    %xmm5, %rax
    btrq    $63, %rax
    movq    %rax, %xmm5

    addsd   %xmm7, %xmm5            /* s = |u| + sqrt(a2) */
    mulsd   %xmm2, %xmm5            /* R = s*lambda */

    movapd  %xmm5, %xmm6
    mulsd   %xmm1, %xmm6            /* CR = cfl*R */

    /* if CR > M (strict), update M and R* */
    ucomisd %xmm4, %xmm6            /* compares xmm6 with xmm4 */
    jbe     .Lnext                  /* not greater (or unordered): skip */
    movapd  %xmm6, %xmm4            /* M = CR */
    movapd  %xmm5, %xmm3            /* R* = R */

.Lnext:
    addq    $56, %rdx               /* next cell: 7 doubles */
    decq    %rcx
    jnz     .Lloop

.Ldone:
    xorpd   %xmm5, %xmm5
    ucomisd %xmm5, %xmm3            /* R* vs 0 */
    jp      .Lnonzero
    jne     .Lnonzero

    /* R* == 0 -> DBL_MAX */
    movabsq $0x7fefffffffffffff, %rax
    movq    %rax, %xmm0
    ret

.Lnonzero:
    movapd  %xmm1, %xmm0            /* cfl */
    divsd   %xmm3, %xmm0            /* cfl / R* */
    ret

    .size spark_cfldt, .-spark_cfldt

    .section .note.GNU-stack,"",@progbits
