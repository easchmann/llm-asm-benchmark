/*  double spark_cfldt(long n, const double *q, double dx, double cfl);
 *
 *  q holds n cells of 7 consecutive doubles each:
 *      q[7*i+0] density
 *      q[7*i+1] x-velocity
 *      q[7*i+2] y-velocity
 *      q[7*i+3] z-velocity
 *      q[7*i+4] pressure
 *      q[7*i+5] gamma
 *      q[7*i+6] internal energy per unit volume
 *
 *  rate_i = (|u_i| + sqrt(gamma_i * p_i / rho_i)) * (1/dx)
 *  result = cfl / max_i rate_i ,  or DBL_MAX if max_i rate_i == 0.
 *
 *  System V AMD64 ABI:  rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl,
 *                       return value in xmm0.
 */

        .file   "spark_cfldt.S"

        .text
        .p2align 4
        .globl  spark_cfldt
        .type   spark_cfldt, @function
spark_cfldt:

        xorpd   %xmm3, %xmm3                /* max_rate = 0.0            */

        movsd   .Lone(%rip), %xmm2
        divsd   %xmm0, %xmm2                /* xmm2 = 1.0/dx (once)      */

        movabs  $0x7fffffffffffffff, %rdx
        movq    %rdx, %xmm4                 /* |x| mask (low 64 bits)    */

        testq   %rdi, %rdi
        jle     .Lmax_ready                 /* no cells -> max_rate = 0  */

        .p2align 4
.Lloop:
        movsd    0(%rsi), %xmm5             /* density                   */
        movsd    8(%rsi), %xmm6             /* x-velocity                */
        movsd   32(%rsi), %xmm7             /* pressure                  */
        movsd   40(%rsi), %xmm8             /* gamma                     */
        addq    $56, %rsi                   /* next cell (7 doubles)     */

        andpd   %xmm4, %xmm6                /* |vx|                      */
        mulsd   %xmm8, %xmm7                /* gamma * p                 */
        divsd   %xmm5, %xmm7                /* gamma * p / rho           */
        sqrtsd  %xmm7, %xmm7                /* sound speed               */
        addsd   %xmm6, %xmm7                /* |vx| + cs                 */
        mulsd   %xmm2, %xmm7                /* rate = (...)*(1/dx)       */

        maxsd   %xmm3, %xmm7                /* returns old max on NaN    */
        movapd  %xmm7, %xmm3                /* max_rate = max(...)       */

        decq    %rdi
        jnz     .Lloop

.Lmax_ready:
        xorpd   %xmm5, %xmm5                /* 0.0                       */
        ucomisd %xmm5, %xmm3                /* max_rate == 0.0 ?         */
        je      .Lreturn_max                /* yes -> DBL_MAX            */

        movsd   %xmm1, %xmm0                /* cfl                       */
        divsd   %xmm3, %xmm0                /* cfl / max_rate            */
        ret

.Lreturn_max:
        movabs  $0x7fefffffffffffff, %rdx   /* DBL_MAX                   */
        movq    %rdx, %xmm0
        ret

        .size   spark_cfldt, .-spark_cfldt

        .section .rodata
        .align  8
.Lone:
        .double 1.0

        .section .note.GNU-stack,"",@progbits
