/* spark_cfldt: largest stable timestep from CFL condition
 *
 * double spark_cfldt(long n, const double *q, double dx, double cfl)
 *   n   -> %rdi
 *   q   -> %rsi
 *   dx  -> %xmm0
 *   cfl -> %xmm1
 *
 * q layout: 7 doubles per cell:
 *   [0] density, [1] vx, [2] vy, [3] vz, [4] pressure, [5] gamma, [6] eint
 *
 * rate_i = (|vx_i| + sqrt(gamma_i*p_i/rho_i)) * (1/dx)
 * result = cfl / max_i(rate_i)   (DBL_MAX if that max is 0)
 *
 * call-id: 899873
 */

    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function
    .align  16
spark_cfldt:
    movapd  %xmm1, %xmm6            /* xmm6 = cfl                     */
    movsd   .LC_one(%rip), %xmm7
    divsd   %xmm0, %xmm7            /* xmm7 = 1.0/dx                  */
    movapd  .LC_abs(%rip), %xmm8    /* sign-mask for fabs             */

    xorpd   %xmm0, %xmm0            /* acc0 = 0                       */
    xorpd   %xmm1, %xmm1            /* acc1 = 0                       */

    movq    %rdi, %rax
    shrq    $1, %rax                /* number of cell pairs           */
    testq   %rax, %rax
    je      .Ltail

    .align  16
.Lloop2:
    /* ---- cell A ---- */
    movsd   8(%rsi), %xmm2          /* vx                             */
    andpd   %xmm8, %xmm2            /* |vx|                           */
    movsd   32(%rsi), %xmm3         /* p                              */
    mulsd   40(%rsi), %xmm3         /* gamma*p                        */
    divsd   (%rsi), %xmm3           /* gamma*p/rho                    */
    sqrtsd  %xmm3, %xmm3            /* cs                             */
    addsd   %xmm3, %xmm2
    maxsd   %xmm2, %xmm0

    /* ---- cell B ---- */
    movsd   64(%rsi), %xmm4
    andpd   %xmm8, %xmm4
    movsd   88(%rsi), %xmm5
    mulsd   96(%rsi), %xmm5
    divsd   56(%rsi), %xmm5
    sqrtsd  %xmm5, %xmm5
    addsd   %xmm5, %xmm4
    maxsd   %xmm4, %xmm1

    addq    $112, %rsi              /* 2 cells * 56 bytes             */
    decq    %rax
    jne     .Lloop2

.Ltail:
    testb   $1, %dil                /* odd cell left over?            */
    je      .Lreduce

    movsd   8(%rsi), %xmm2
    andpd   %xmm8, %xmm2
    movsd   32(%rsi), %xmm3
    mulsd   40(%rsi), %xmm3
    divsd   (%rsi), %xmm3
    sqrtsd  %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    maxsd   %xmm2, %xmm0

.Lreduce:
    maxsd   %xmm1, %xmm0            /* largest (|vx|+cs)              */
    mulsd   %xmm7, %xmm0            /* * (1/dx)  -> largest rate      */

    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm0
    jbe     .Lzero                  /* rate == 0  -> DBL_MAX          */

    divsd   %xmm0, %xmm6            /* cfl / rate                     */
    movapd  %xmm6, %xmm0
    ret

.Lzero:
    movsd   .LC_max(%rip), %xmm0
    ret

    .size   spark_cfldt, .-spark_cfldt

    .section .rodata
    .align  16
.LC_abs:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.LC_one:
    .quad   0x3ff0000000000000      /* 1.0     */
.LC_max:
    .quad   0x7fefffffffffffff      /* DBL_MAX */

    .section .note.GNU-stack,"",@progbits
