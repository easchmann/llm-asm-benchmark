/* double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 * SysV AMD64 ABI:
 *   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl, return in xmm0.
 *
 * Per cell i: rate_i = (|u| + sqrt(gamma*p/rho)) * (1/dx).
 * Scaling by the positive constant 1/dx is monotone under IEEE rounding,
 * so max_i(rate_i) == max_i(|u|+c_i) * (1/dx). The maximum is therefore
 * taken over the unscaled speeds and multiplied once at the end.
 */

        .section .rodata
        .p2align 3
.Lone:
        .double 1.0
.Ldblmax:
        .quad 0x7FEFFFFFFFFFFFFF        /* DBL_MAX */

        .text
        .globl  spark_cfldt
        .type   spark_cfldt, @function
spark_cfldt:
        /* xmm8 = 1.0 / dx */
        movsd   .Lone(%rip), %xmm8
        divsd   %xmm0, %xmm8

        /* xmm7 = 0x7FFFFFFFFFFFFFFF (absolute-value mask) */
        pcmpeqd %xmm7, %xmm7
        psrlq   $1, %xmm7

        /* xmm2 = running maximum of (|u| + c), starts at 0 */
        xorpd   %xmm2, %xmm2

        mov     %rdi, %rcx
        test    %rcx, %rcx
        jle     .Lreduce

.Lloop:
        movsd   8(%rsi), %xmm3          /* u              */
        andpd   %xmm7, %xmm3            /* |u|            */

        movsd   0(%rsi), %xmm4          /* rho            */
        movsd   32(%rsi), %xmm5         /* p              */
        movsd   40(%rsi), %xmm6         /* gamma          */
        mulsd   %xmm5, %xmm6            /* gamma * p      */
        divsd   %xmm4, %xmm6            /* gamma*p / rho  */
        sqrtsd  %xmm6, %xmm6            /* c              */

        addsd   %xmm6, %xmm3            /* |u| + c        */
        maxsd   %xmm3, %xmm2            /* running max    */

        add     $56, %rsi               /* next cell: 7 doubles */
        dec     %rcx
        jnz     .Lloop

.Lreduce:
        mulsd   %xmm8, %xmm2            /* max rate = maxspeed / dx */

        xorpd   %xmm9, %xmm9
        ucomisd %xmm9, %xmm2
        jne     .Lnonzero
        jp      .Lnonzero               /* unordered: not equal to zero */

        /* largest rate is zero: return DBL_MAX */
        movsd   .Ldblmax(%rip), %xmm0
        ret

.Lnonzero:
        movsd   %xmm1, %xmm0            /* cfl / rate */
        divsd   %xmm2, %xmm0
        ret

        .size   spark_cfldt, .-spark_cfldt

        .section .note.GNU-stack,"",@progbits
