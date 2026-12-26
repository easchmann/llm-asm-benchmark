/* double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 * Computes the CFL timestep:
 *   a_i^2 = gamma_i * p_i / rho_i
 *   s_i   = |u_i| + sqrt(a_i^2)
 *   R_i   = s_i / dx
 *   R*    = max(0, max_i R_i)
 *   result = cfl / R*   if R* != 0
 *          = DBL_MAX    if R* == 0
 *
 * Cell layout: 7 doubles per cell:
 *   [0] rho  [1] u  [2] v  [3] w  [4] p  [5] gamma  [6] e
 */
    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function
spark_cfldt:
    /* System V AMD64: rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl */
    movq    $0x7FEFFFFFFFFFFFFF, %rax        /* DBL_MAX bit pattern */
    movq    %rax, %xmm7                      /* xmm7 = DBL_MAX      */
    pxor    %xmm2, %xmm2                     /* xmm2 = R* = 0.0     */
    movaps  .Labs_mask(%rip), %xmm4          /* xmm4 = |abs| mask   */

.Lloop:
    movsd   (%rsi),   %xmm3                  /* xmm3 = rho          */
    movsd   8(%rsi),  %xmm5                  /* xmm5 = u            */
    movsd   40(%rsi), %xmm6                  /* xmm6 = gamma        */
    mulsd   32(%rsi), %xmm6                  /* xmm6 = gamma * p    */
    divsd   %xmm3,    %xmm6                  /* xmm6 = a^2          */
    sqrtsd  %xmm6,    %xmm6                  /* xmm6 = a            */
    andpd   %xmm4,    %xmm5                  /* xmm5 = |u|          */
    addsd   %xmm5,    %xmm6                  /* xmm6 = s = |u| + a  */
    divsd   %xmm0,    %xmm6                  /* xmm6 = R = s / dx   */
    maxsd   %xmm6,    %xmm2                  /* R* = max(R*, R)     */
    addq    $56, %rsi                        /* advance to next cell*/
    subq    $1, %rdi
    jne     .Lloop

    /* R* == 0 ? */
    pxor    %xmm6, %xmm6
    ucomisd %xmm2, %xmm6
    jne     .Ldiv
    movaps  %xmm7, %xmm0                     /* return DBL_MAX      */
    ret
.Ldiv:
    movaps  %xmm1, %xmm0                     /* xmm0 = cfl          */
    divsd   %xmm2, %xmm0                     /* xmm0 = cfl / R*     */
    ret
.Lend:
    .size   spark_cfldt, .Lend - spark_cfldt

    .section .rodata
    .align 16
.Labs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
