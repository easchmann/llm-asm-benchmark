/*
 * double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 * System V AMD64 calling convention:
 *   %rdi  = n
 *   %rsi  = q
 *   %xmm0 = dx
 *   %xmm1 = cfl
 *
 * Each cell is 7 doubles (56 bytes):
 *   q[7i+0] = density rho
 *   q[7i+1] = x-velocity u
 *   q[7i+2] = y-velocity
 *   q[7i+3] = z-velocity
 *   q[7i+4] = pressure p
 *   q[7i+5] = gamma
 *   q[7i+6] = internal energy
 */
    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function

spark_cfldt:
    /* Preserve dx and cfl for the epilogue. */
    vmovapd %xmm0, %xmm8                 /* %xmm8 = dx            */
    vmovapd %xmm1, %xmm9                 /* %xmm9 = cfl           */

    /* maxrate accumulator = 0 */
    vxorpd  %xmm10, %xmm10, %xmm10

    /* loop counter: n cells */
    movq    %rdi, %rcx

.Lloop:
    /* rate = (|u| + sqrt(gamma * p / rho)) * (1 / dx) */

    vmovsd  32(%rsi), %xmm0              /* %xmm0 = p             */
    vmovsd  40(%rsi), %xmm1              /* %xmm1 = gamma         */
    vmulsd  %xmm1, %xmm0, %xmm0          /* %xmm0 = gamma * p     */

    vmovsd  (%rsi), %xmm2                /* %xmm2 = rho           */
    vdivsd  %xmm2, %xmm0, %xmm0          /* %xmm0 = gamma*p/rho   */
    vsqrtsd %xmm0, %xmm0, %xmm0          /* %xmm0 = sound speed   */

    vmovsd  8(%rsi), %xmm1               /* %xmm1 = u             */
    vandpd  .Labsmask(%rip), %xmm1, %xmm1 /* %xmm1 = |u|          */
    vaddsd  %xmm0, %xmm1, %xmm1          /* %xmm1 = |u| + cs      */

    /* Divide by dx here so the accumulator tracks "rate" directly;
       dx is a positive constant across the loop. */
    vdivsd  %xmm8, %xmm1, %xmm1          /* %xmm1 = speed / dx    */

    vmaxsd  %xmm1, %xmm10, %xmm10        /* maxrate = max(maxrate, rate) */

    addq    $56, %rsi                    /* next cell (7 doubles) */
    decq    %rcx
    jnz     .Lloop

    /*
     * %xmm10 = maxrate.
     * If maxrate == 0, return DBL_MAX, else return cfl / maxrate.
     */
    vxorpd  %xmm0, %xmm0, %xmm0
    vucomisd %xmm10, %xmm0
    jne     .Lnonzero

    /* maxrate == 0: return DBL_MAX */
    vmovsd  .Ldblmax(%rip), %xmm0
    ret

.Lnonzero:
    /* return cfl / maxrate */
    vdivsd  %xmm10, %xmm9, %xmm0
    ret

    .size   spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 16
.Labsmask:
    /* |x| mask for a double (clear the sign bit) */
    .quad 0x7fffffffffffffff
.Ldblmax:
    /* DBL_MAX */
    .quad 0x7fefffffffffffff
