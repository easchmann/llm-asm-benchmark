/* x86-64 AT&T-syntax implementation of spark_rkupdate
 *
 * void spark_rkupdate(long n, const double *s0, double *s,
 *                      const double *flux, double dt, double dx,
 *                      double c1, double c2, double c3,
 *                      double smalldens, double smalle)
 *
 * Integer args : rdi=n, rsi=s0, rdx=s, rcx=flux
 * FP args      : xmm0=dt, xmm1=dx, xmm2=c1, xmm3=c2, xmm4=c3,
 *                xmm5=smalldens, xmm6=smalle
 */

    .section .rodata
    .align 8
.Lone:
    .double 1.0
.Lhalf:
    .double 0.5

    .text
    .globl spark_rkupdate
    .type spark_rkupdate,@function

/* Computes U_w = c1*U0_w + c2*Us_w - theta*DF_w for component offset
 * "off" (0,8,16,24,32 bytes within a cell / within a face), leaving
 * the result in register "resreg".
 *
 * Fixed registers while this macro runs:
 *   xmm0 = theta, xmm1 = 1/dx, xmm2 = c1, xmm3 = c2
 *   xmm4 = rho0 (density from s0), xmm7 = rhos (density from s)
 *   xmm8, xmm9, xmm10 = scratch
 */
    .macro DOCOMP off, resreg
.if \off == 0
    movsd   %xmm4, %xmm8
    movsd   %xmm7, %xmm9
.else
    movsd   \off(%rsi), %xmm8
    mulsd   %xmm4, %xmm8
    movsd   \off(%rdx), %xmm9
    mulsd   %xmm7, %xmm9
.endif
    mulsd   %xmm2, %xmm8
    mulsd   %xmm3, %xmm9
    addsd   %xmm9, %xmm8
    movsd   (\off+40)(%rcx), %xmm10
    subsd   \off(%rcx), %xmm10
    mulsd   %xmm1, %xmm10
    mulsd   %xmm0, %xmm10
    subsd   %xmm10, %xmm8
    movsd   %xmm8, \resreg
    .endm

spark_rkupdate:
    /* theta = c3 * dt  (overwrite xmm0) */
    mulsd   %xmm4, %xmm0

    /* recip_dx = 1.0 / dx  (overwrite xmm1) */
    movsd   .Lone(%rip), %xmm7
    divsd   %xmm1, %xmm7
    movsd   %xmm7, %xmm1

    test    %rdi, %rdi
    jle     .Ldone

.Lloop:
    movsd   (%rsi), %xmm4      /* rho0 */
    movsd   (%rdx), %xmm7      /* rhos */

    DOCOMP  0, %xmm11          /* rho~ */
    DOCOMP  8, %xmm12          /* mx~  */
    DOCOMP  16, %xmm13         /* my~  */
    DOCOMP  24, %xmm14         /* mz~  */
    DOCOMP  32, %xmm15         /* E~   */

    /* rho+ = max(rho~, smalldens) */
    maxsd   %xmm5, %xmm11

    /* u+ = m~ / rho+ */
    divsd   %xmm11, %xmm12
    divsd   %xmm11, %xmm13
    divsd   %xmm11, %xmm14

    /* q~ -> q+ = max(smalle, E~/rho+) */
    divsd   %xmm11, %xmm15
    maxsd   %xmm6, %xmm15

    /* k+ = 0.5*(ux^2+uy^2+uz^2) */
    movsd   %xmm12, %xmm8
    mulsd   %xmm12, %xmm8
    movsd   %xmm13, %xmm9
    mulsd   %xmm13, %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm14, %xmm9
    mulsd   %xmm14, %xmm9
    addsd   %xmm9, %xmm8
    mulsd   .Lhalf(%rip), %xmm8

    /* e+ = max(smalle, q+ - k+) */
    movsd   %xmm15, %xmm9
    subsd   %xmm8, %xmm9
    maxsd   %xmm6, %xmm9

    movsd   %xmm11, (%rdx)
    movsd   %xmm12, 8(%rdx)
    movsd   %xmm13, 16(%rdx)
    movsd   %xmm14, 24(%rdx)
    movsd   %xmm15, 32(%rdx)
    movsd   %xmm9, 40(%rdx)

    add     $48, %rsi
    add     $48, %rdx
    add     $40, %rcx
    dec     %rdi
    jnz     .Lloop

.Ldone:
    ret

    .size spark_rkupdate, . - spark_rkupdate
