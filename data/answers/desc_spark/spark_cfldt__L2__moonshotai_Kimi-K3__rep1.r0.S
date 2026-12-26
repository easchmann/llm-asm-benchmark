/* spark_cfldt: CFL-limited timestep
 *
 * double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 *   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
 *
 * Per cell i (stride 7 doubles, 56 bytes):
 *   rho   = q[7*i+0]   (offset  0)
 *   u     = q[7*i+1]   (offset  8)
 *   p     = q[7*i+4]   (offset 32)
 *   gamma = q[7*i+5]   (offset 40)
 *   a2 = gamma*p/rho, s = |u| + sqrt(a2), R = s*(1/dx)
 * R* = max(0, R_i) via the specified comparison cfl*R_i > cfl*R*.
 * Result: cfl/R* if R* != 0, else DBL_MAX.
 *
 * Uses only SSE2. All registers touched are caller-saved.
 */

    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function
spark_cfldt:
    movsd   .Lone(%rip), %xmm2
    divsd   %xmm0, %xmm2          /* xmm2 = lambda = 1/dx            */

    pcmpeqd %xmm5, %xmm5
    psrlq   $1, %xmm5             /* xmm5 = 0x7fff...fff (abs mask)  */

    xorpd   %xmm3, %xmm3          /* xmm3 = R*  = 0                  */
    xorpd   %xmm8, %xmm8          /* xmm8 = cfl*R* = cfl*0 = +0      */

    test    %rdi, %rdi
    jle     .Lfinish

.Lloop:
    movsd   40(%rsi), %xmm4       /* gamma                           */
    mulsd   32(%rsi), %xmm4       /* gamma*p                         */
    divsd   0(%rsi), %xmm4        /* a2 = gamma*p/rho                */
    sqrtsd  %xmm4, %xmm4          /* sqrt(a2)                        */

    movsd   8(%rsi), %xmm6        /* u                               */
    andpd   %xmm5, %xmm6          /* |u|                             */
    addsd   %xmm6, %xmm4          /* s = |u| + sqrt(a2)              */
    mulsd   %xmm2, %xmm4          /* R_i = s*lambda                  */

    movapd  %xmm1, %xmm6
    mulsd   %xmm4, %xmm6          /* t = cfl*R_i                     */

    ucomisd %xmm8, %xmm6          /* t ? cfl*R*                      */
    jbe     .Lskip                /* skip unless cfl*R_i > cfl*R*    */
    movapd  %xmm4, %xmm3          /* R* = R_i                        */
    movapd  %xmm6, %xmm8          /* cfl*R* = cfl*R_i                */
.Lskip:
    add     $56, %rsi
    dec     %rdi
    jne     .Lloop

.Lfinish:
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm3          /* R* ? 0                          */
    jp      .Ldivide              /* NaN counts as != 0 (as in C)    */
    je      .Ldblmax              /* R* == 0 -> DBL_MAX              */

.Ldivide:
    movapd  %xmm1, %xmm0
    divsd   %xmm3, %xmm0          /* cfl / R*                        */
    ret

.Ldblmax:
    movabs  $0x7FEFFFFFFFFFFFFF, %rax   /* DBL_MAX */
    movq    %rax, %xmm0
    ret

    .size   spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 8
.Lone:
    .double 1.0

    .section .note.GNU-stack,"",@progbits
