/*
 * double spark_cfldt(long n, const double *q, double dx, double cfl);
 *
 * q: 7 doubles per cell (56 bytes), order:
 *    0 rho , 1 u , 2 v , 3 w , 4 p , 5 gamma , 6 e (internal energy)
 *
 * maxrate = max_i ( (|u[i]| + sqrt(gamma[i]*p[i]/rho[i])) / dx )
 * result  = maxrate != 0 ? cfl / maxrate : DBL_MAX
 *
 * System V AMD64: rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
 * The rate is formed with a plain division by dx (rate = (...)/dx) so the
 * rounding sequence matches the straightforward C evaluation of the loop.
 */

        .text
        .globl  spark_cfldt
        .type   spark_cfldt, @function
        .p2align 4
spark_cfldt:
        /* rdi = n, rsi = q, xmm0 = dx (kept), xmm1 = cfl (kept) */

        xorpd   %xmm7, %xmm7              /* maxrate = 0.0                    */
        movapd  .Lsignmask(%rip), %xmm2   /* sign-bit mask used for |u|       */

        test    %rdi, %rdi
        jle     .Ldone                    /* n <= 0 -> maxrate stays 0        */

        .p2align 4
.Lloop:
        movsd    0(%rsi), %xmm3           /* rho                              */
        movsd    8(%rsi), %xmm4           /* u                                */
        movsd   32(%rsi), %xmm5           /* p                                */
        movsd   40(%rsi), %xmm6           /* gamma                            */

        andpd   %xmm2, %xmm4              /* |u|                              */
        mulsd   %xmm5, %xmm6              /* gamma * p                        */
        divsd   %xmm3, %xmm6              /* gamma * p / rho                  */
        sqrtsd  %xmm6, %xmm6              /* sqrt(gamma*p/rho)                */
        addsd   %xmm4, %xmm6              /* |u| + sound speed                */
        divsd   %xmm0, %xmm6              /* rate = (|u| + c) / dx            */
        maxsd   %xmm6, %xmm7              /* maxrate = max(maxrate, rate)     */

        add     $56, %rsi                 /* next cell (56 bytes)             */
        dec     %rdi
        jne     .Lloop

.Ldone:
        xorpd   %xmm6, %xmm6              /* 0.0                              */
        ucomisd %xmm6, %xmm7              /* compare maxrate ? 0.0            */
        jbe     .Lempty                   /* maxrate <= 0 (or unordered)      */
        movapd  %xmm1, %xmm0              /* cfl                              */
        divsd   %xmm7, %xmm0              /* cfl / maxrate                    */
        ret

.Lempty:
        movsd   .Ldblmax(%rip), %xmm0     /* DBL_MAX                          */
        ret

        .size   spark_cfldt, .-spark_cfldt

        .section .rodata
        .p2align 4
.Lsignmask:
        .quad   0x8000000000000000
        .quad   0x0000000000000000
.Ldblmax:
        .quad   0x7FEFFFFFFFFFFFFF        /* DBL_MAX                          */

        .section .note.GNU-stack,"",@progbits
