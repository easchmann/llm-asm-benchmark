/* spark_rkupdate: Runge-Kutta stage conservative update.
 *
 * void spark_rkupdate(long n, const double *s0, double *s,
 *                     const double *flux, double dt, double dx,
 *                     double c1, double c2, double c3,
 *                     double smalldens, double smalle)
 *
 * SysV AMD64:
 *   rdi = n, rsi = s0, rdx = s, rcx = flux
 *   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2,
 *   xmm4 = c3, xmm5 = smalldens, xmm6 = smalle
 *
 * Per cell:
 *   U~ = c1*U0 + c2*Us + (c3*dt/dx)*(F- - F+)
 *   rho+ = max(rho~, smalldens)
 *   u+   = m~ / rho+
 *   q+   = max(smalle, E~ / rho+)
 *   e+   = max(smalle, q+ - 0.5*|u+|^2)
 */

    .section .rodata
    .align 8
.LC_half:
    .double 0.5

    .text
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function
spark_rkupdate:
    movq    %rdi, %r8               /* loop counter = n            */
    vmulsd  %xmm0, %xmm4, %xmm4     /* xmm4 = theta = c3*dt        */
    vdivsd  %xmm1, %xmm4, %xmm4     /* xmm4 = theta/dx             */
    vmovsd  .LC_half(%rip), %xmm15  /* xmm15 = 0.5                 */

    .p2align 4
.Lloop:
    vmovsd  (%rsi), %xmm0           /* rho0                        */
    vmovsd  (%rdx), %xmm1           /* rhos                        */

    /* ---- density ---- */
    vmulsd  %xmm2, %xmm0, %xmm7     /* c1*rho0                     */
    vmulsd  %xmm3, %xmm1, %xmm8     /* c2*rhos                     */
    vaddsd  %xmm8, %xmm7, %xmm7
    vmovsd  (%rcx), %xmm8
    vsubsd  40(%rcx), %xmm8, %xmm8  /* F- - F+                     */
    vmulsd  %xmm4, %xmm8, %xmm8     /* (theta/dx)*(F- - F+)        */
    vaddsd  %xmm8, %xmm7, %xmm7     /* rho~                        */
    vmaxsd  %xmm5, %xmm7, %xmm7     /* rho+                        */
    vmovsd  %xmm7, (%rdx)

    /* ---- x-velocity ---- */
    vmovsd  8(%rsi), %xmm8
    vmulsd  %xmm0, %xmm8, %xmm8     /* m0x                         */
    vmulsd  %xmm2, %xmm8, %xmm8     /* c1*m0x                      */
    vmovsd  8(%rdx), %xmm9
    vmulsd  %xmm1, %xmm9, %xmm9
    vmulsd  %xmm3, %xmm9, %xmm9     /* c2*msx                      */
    vaddsd  %xmm9, %xmm8, %xmm8
    vmovsd  8(%rcx), %xmm10
    vsubsd  48(%rcx), %xmm10, %xmm10
    vmulsd  %xmm4, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm8, %xmm8    /* m~x                         */
    vdivsd  %xmm7, %xmm8, %xmm8     /* ux+                         */
    vmovsd  %xmm8, 8(%rdx)
    vmulsd  %xmm8, %xmm8, %xmm13    /* |u|^2 accumulator           */

    /* ---- y-velocity ---- */
    vmovsd  16(%rsi), %xmm8
    vmulsd  %xmm0, %xmm8, %xmm8
    vmulsd  %xmm2, %xmm8, %xmm8
    vmovsd  16(%rdx), %xmm9
    vmulsd  %xmm1, %xmm9, %xmm9
    vmulsd  %xmm3, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8
    vmovsd  16(%rcx), %xmm10
    vsubsd  56(%rcx), %xmm10, %xmm10
    vmulsd  %xmm4, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm8, %xmm8
    vdivsd  %xmm7, %xmm8, %xmm8     /* uy+                         */
    vmovsd  %xmm8, 16(%rdx)
    vmulsd  %xmm8, %xmm8, %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13

    /* ---- z-velocity ---- */
    vmovsd  24(%rsi), %xmm8
    vmulsd  %xmm0, %xmm8, %xmm8
    vmulsd  %xmm2, %xmm8, %xmm8
    vmovsd  24(%rdx), %xmm9
    vmulsd  %xmm1, %xmm9, %xmm9
    vmulsd  %xmm3, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8
    vmovsd  24(%rcx), %xmm10
    vsubsd  64(%rcx), %xmm10, %xmm10
    vmulsd  %xmm4, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm8, %xmm8
    vdivsd  %xmm7, %xmm8, %xmm8     /* uz+                         */
    vmovsd  %xmm8, 24(%rdx)
    vmulsd  %xmm8, %xmm8, %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13

    /* ---- total energy per mass ---- */
    vmovsd  32(%rsi), %xmm8
    vmulsd  %xmm0, %xmm8, %xmm8     /* E0 = rho0*q0                */
    vmulsd  %xmm2, %xmm8, %xmm8
    vmovsd  32(%rdx), %xmm9
    vmulsd  %xmm1, %xmm9, %xmm9     /* Es = rhos*qs                */
    vmulsd  %xmm3, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8
    vmovsd  32(%rcx), %xmm10
    vsubsd  72(%rcx), %xmm10, %xmm10
    vmulsd  %xmm4, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm8, %xmm8    /* E~                          */
    vdivsd  %xmm7, %xmm8, %xmm8     /* E~/rho+                     */
    vmaxsd  %xmm6, %xmm8, %xmm8     /* q+                          */
    vmovsd  %xmm8, 32(%rdx)

    /* ---- internal energy per mass ---- */
    vmulsd  %xmm15, %xmm13, %xmm13  /* k+ = 0.5*|u+|^2             */
    vsubsd  %xmm13, %xmm8, %xmm9    /* q+ - k+                     */
    vmaxsd  %xmm6, %xmm9, %xmm9     /* e+                          */
    vmovsd  %xmm9, 40(%rdx)

    addq    $48, %rsi               /* next s0 cell                */
    addq    $48, %rdx               /* next s cell                 */
    addq    $40, %rcx               /* next flux face              */
    decq    %r8
    jnz     .Lloop

    ret
    .size   spark_rkupdate, .-spark_rkupdate

    .section .note.GNU-stack,"",@progbits
