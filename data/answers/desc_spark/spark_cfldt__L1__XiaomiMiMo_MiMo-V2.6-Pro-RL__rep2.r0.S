/*
 * double spark_cfldt(long n, const double *q, double dx, double cfl);
 *
 * q layout: 7 doubles per cell (56 bytes):
 *   0: rho, 1: u, 2: v, 3: w, 4: p, 5: gamma, 6: internal energy
 *
 * rate(i) = (|u[i]| + sqrt(gamma[i] * p[i] / rho[i])) * (1/dx)
 * result  = cfl / max_i rate(i)   if max_i rate(i) != 0, else DBL_MAX
 *
 * System V AMD64 ABI:  rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
 * No calls, no callee-saved registers touched, SSE2 only.
 */

        .text
        .globl  spark_cfldt
        .type   spark_cfldt, @function
        .p2align 4
spark_cfldt:
        /* rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl (kept in xmm1) */

        xorpd   %xmm7, %xmm7              /* maxrate = 0.0            */
        movsd   .Lone(%rip), %xmm8        /* 1.0                      */
        divsd   %xmm0, %xmm8              /* invdx = 1.0 / dx         */
        movapd  .Lsignmask(%rip), %xmm2   /* sign-bit mask for abs    */

        test    %rdi, %rdi
        jle     .Ldone                    /* n <= 0 -> maxrate = 0    */

        .p2align 4
.Lloop:
        movsd    0(%rsi), %xmm3           /* rho                      */
        movsd    8(%rsi), %xmm4           /* u                        */
        movsd   32(%rsi), %xmm5           /* p                        */
        movsd   40(%rsi), %xmm6           /* gamma                    */

        andpd   %xmm2, %xmm4              /* |u|                      */
        mulsd   %xmm5, %xmm6              /* gamma * p                */
        divsd   %xmm3, %xmm6              /* gamma * p / rho          */
        sqrtsd  %xmm6, %xmm6              /* sqrt(gamma*p/rho)        */
        addsd   %xmm4, %xmm6              /* |u| + sound speed        */
        mulsd   %xmm8, %xmm6              /* rate = (...) * (1/dx)    */
        maxsd   %xmm6, %xmm7              /* maxrate = max(maxrate,rate) */

        add     $56, %rsi                 /* next cell (56 bytes)     */
        dec     %rdi
        jne     .Lloop

.Ldone:
        xorpd   %xmm6, %xmm6              /* 0.0                      */
        ucomisd %xmm6, %xmm7              /* maxrate ? 0.0            */
        jbe     .Lempty                   /* maxrate <= 0 (or unord.) */
        movapd  %xmm1, %xmm0              /* cfl                      */
        divsd   %xmm7, %xmm0              /* cfl / maxrate            */
        ret

.Lempty:
        movsd   .Ldblmax(%rip), %xmm0     /* DBL_MAX                  */
        ret

        .size   spark_cfldt, .-spark_cfldt

        .section .rodata
        .p2align 4
.Lsignmask:
        .quad   0x8000000000000000
        .quad   0x0000000000000000
.Lone:
        .quad   0x3FF0000000000000        /* 1.0                      */
.Ldblmax:
        .quad   0x7FEFFFFFFFFFFFFF        /* DBL_MAX                  */

        .section .note.GNU-stack,"",@progbits
