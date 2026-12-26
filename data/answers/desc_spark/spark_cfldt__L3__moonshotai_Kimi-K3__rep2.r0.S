/*
 * double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 * System V calling convention:
 *   rdi  = n        (number of cells)
 *   rsi  = q        (7 doubles per cell: rho, vx, vy, vz, p, gamma, e)
 *   xmm0 = dx
 *   xmm1 = cfl
 *
 * For each cell i:
 *   rate_i = ( |vx_i| + sqrt(gamma_i * p_i / rho_i) ) / dx
 * Returns:
 *   cfl / max(rate_i), or DBL_MAX when the maximum rate is zero.
 */
    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function
spark_cfldt:
    pxor    %xmm6, %xmm6              /* max_rate accumulator = 0.0   */
    testq   %rdi, %rdi
    jle     .Lfinish                  /* n <= 0: nothing to do        */

    movq    %rsi, %rdx                /* walking pointer into q       */
    movq    %rdi, %rcx                /* cells remaining              */

    .p2align 4
.Lcell_loop:
    /* sound speed: cs = sqrt(gamma * p / rho) */
    movsd    0(%rdx), %xmm2           /* rho                          */
    movsd   32(%rdx), %xmm3           /* p                            */
    mulsd   40(%rdx), %xmm3           /* gamma * p                    */
    divsd   %xmm2,    %xmm3           /* gamma * p / rho              */
    sqrtsd  %xmm3,    %xmm3           /* cs                           */

    /* rate = (|vx| + cs) / dx */
    movsd    8(%rdx), %xmm4           /* vx                           */
    andpd   .Labsmask(%rip), %xmm4    /* |vx|                         */
    addsd   %xmm4, %xmm3              /* |vx| + cs                    */
    divsd   %xmm0, %xmm3              /* rate_i = (|vx| + cs) / dx    */

    maxsd   %xmm3, %xmm6              /* max_rate = max(max, rate_i)  */

    addq    $56, %rdx                 /* next cell: 7 * 8 bytes       */
    decq    %rcx
    jnz     .Lcell_loop

.Lfinish:
    pxor    %xmm2, %xmm2
    ucomisd %xmm2, %xmm6              /* max_rate == 0.0 ?            */
    je      .Ldbl_max

    movsd   %xmm1, %xmm0              /* dx no longer needed          */
    divsd   %xmm6, %xmm0              /* return cfl / max_rate        */
    ret

.Ldbl_max:
    movsd   .Ldblmax(%rip), %xmm0     /* return DBL_MAX               */
    ret

    .size   spark_cfldt, .-spark_cfldt

    .section .rodata
    .p2align 4
.Labsmask:                            /* clears the sign bit          */
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
    .p2align 3
.Ldblmax:
    .quad   0x7fefffffffffffff        /* DBL_MAX                      */

    .section .note.GNU-stack,"",@progbits
