/* spark_rkupdate: Runge-Kutta stage update
 *
 * void spark_rkupdate(long n, const double *s0, double *s,
 *                     const double *flux, double dt, double dx,
 *                     double c1, double c2, double c3,
 *                     double smalldens, double smalle)
 *
 * rdi = n
 * rsi = s0
 * rdx = s
 * rcx = flux
 * xmm0 = dt, xmm1 = dx, xmm2 = c1 (a), xmm3 = c2 (b), xmm4 = c3 (c)
 * xmm5 = smalldens, xmm6 = smalle
 *
 * state layout per cell (6 doubles): rho, vx, vy, vz, q(total e/mass), e(int)
 * flux layout per face (5 doubles): mass, mom_x, mom_y, mom_z, energy
 *
 * U = a*U0 + b*Us - (c*dt/dx)*(F+ - F-)
 * rho+ = max(rho~, smalldens)
 * u+   = m~ / rho+
 * q+   = max(smalle, E~ / rho+)
 * k+   = 0.5*|u+|^2
 * e+   = max(smalle, q+ - k+)
 */

        .text
        .globl  spark_rkupdate
        .type   spark_rkupdate, @function
spark_rkupdate:
        .cfi_startproc

        testq   %rdi, %rdi
        jle     .Ldone

        /* g = c3 * dt / dx */
        vmulsd  %xmm0, %xmm4, %xmm0        /* dt*c3 = theta */
        vdivsd  %xmm1, %xmm0, %xmm10       /* xmm10 = g = theta/dx (scalar) */

        /* loop-invariant scalars:
         *   xmm8  = a         (c1)
         *   xmm9  = b         (c2)
         *   xmm10 = g
         *   xmm11 = smalldens
         *   xmm12 = smalle
         *   xmm13 = 0.5
         */
        vmovapd %xmm2, %xmm8
        vmovapd %xmm3, %xmm9
        vmovapd %xmm5, %xmm11
        vmovapd %xmm6, %xmm12

        movq    $0x3fe0000000000000, %rax  /* 0.5 */
        vmovq   %rax, %xmm13

        /* pointers:
         *   rsi = &s0[6*i]
         *   rdx = &s[6*i]
         *   rcx = &flux[5*i]  (left face; right face at +40)
         */
        .p2align 4
.Lloop:
        /* ---- U^0 components (from s0), scaled by a ---- */
        vmovsd  0(%rsi), %xmm0             /* rho0 */
        vmovsd  8(%rsi), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1        /* rho0*vx0 */
        vmovsd  16(%rsi), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2        /* rho0*vy0 */
        vmovsd  24(%rsi), %xmm3
        vmulsd  %xmm0, %xmm3, %xmm3        /* rho0*vz0 */
        vmovsd  32(%rsi), %xmm4
        vmulsd  %xmm0, %xmm4, %xmm4        /* rho0*q0  */

        vmulsd  %xmm8, %xmm0, %xmm0        /* a*rho0      -> acc rho */
        vmulsd  %xmm8, %xmm1, %xmm1        /* a*rho0*vx0  -> acc mx  */
        vmulsd  %xmm8, %xmm2, %xmm2        /* a*rho0*vy0  -> acc my  */
        vmulsd  %xmm8, %xmm3, %xmm3        /* a*rho0*vz0  -> acc mz  */
        vmulsd  %xmm8, %xmm4, %xmm4        /* a*rho0*q0   -> acc E   */

        /* ---- U^s components (from s), scaled by b, accumulated ---- */
        vmovsd  0(%rdx), %xmm5             /* rhos */
        vmulsd  %xmm9, %xmm5, %xmm6        /* b*rhos */
        vaddsd  %xmm6, %xmm0, %xmm0        /* acc rho */

        vmovsd  8(%rdx), %xmm7
        vmulsd  %xmm5, %xmm7, %xmm7        /* rhos*vxs */
        vmulsd  %xmm9, %xmm7, %xmm7
        vaddsd  %xmm7, %xmm1, %xmm1        /* acc mx */

        vmovsd  16(%rdx), %xmm7
        vmulsd  %xmm5, %xmm7, %xmm7
        vmulsd  %xmm9, %xmm7, %xmm7
        vaddsd  %xmm7, %xmm2, %xmm2        /* acc my */

        vmovsd  24(%rdx), %xmm7
        vmulsd  %xmm5, %xmm7, %xmm7
        vmulsd  %xmm9, %xmm7, %xmm7
        vaddsd  %xmm7, %xmm3, %xmm3        /* acc mz */

        vmovsd  32(%rdx), %xmm7
        vmulsd  %xmm5, %xmm7, %xmm7
        vmulsd  %xmm9, %xmm7, %xmm7
        vaddsd  %xmm7, %xmm4, %xmm4        /* acc E */

        /* ---- subtract g * (F+ - F-) ---- */
        vmovsd  40(%rcx), %xmm5            /* F+ mass */
        vsubsd  0(%rcx), %xmm5, %xmm5
        vmulsd  %xmm10, %xmm5, %xmm5
        vsubsd  %xmm5, %xmm0, %xmm0        /* rho~ */

        vmovsd  48(%rcx), %xmm5
        vsubsd  8(%rcx), %xmm5, %xmm5
        vmulsd  %xmm10, %xmm5, %xmm5
        vsubsd  %xmm5, %xmm1, %xmm1        /* mx~ */

        vmovsd  56(%rcx), %xmm5
        vsubsd  16(%rcx), %xmm5, %xmm5
        vmulsd  %xmm10, %xmm5, %xmm5
        vsubsd  %xmm5, %xmm2, %xmm2        /* my~ */

        vmovsd  64(%rcx), %xmm5
        vsubsd  24(%rcx), %xmm5, %xmm5
        vmulsd  %xmm10, %xmm5, %xmm5
        vsubsd  %xmm5, %xmm3, %xmm3        /* mz~ */

        vmovsd  72(%rcx), %xmm5
        vsubsd  32(%rcx), %xmm5, %xmm5
        vmulsd  %xmm10, %xmm5, %xmm5
        vsubsd  %xmm5, %xmm4, %xmm4        /* E~ */

        /* ---- floors and primitives ---- */
        vmaxsd  %xmm11, %xmm0, %xmm0       /* rho+ = max(rho~, smalldens) */

        vdivsd  %xmm0, %xmm1, %xmm1        /* ux */
        vdivsd  %xmm0, %xmm2, %xmm2        /* uy */
        vdivsd  %xmm0, %xmm3, %xmm3        /* uz */
        vdivsd  %xmm0, %xmm4, %xmm4        /* E~/rho+ */
        vmaxsd  %xmm12, %xmm4, %xmm4       /* q+ = max(smalle, .) */

        vmulsd  %xmm1, %xmm1, %xmm5        /* ux^2 */
        vmulsd  %xmm2, %xmm2, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vmulsd  %xmm3, %xmm3, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5        /* |u|^2 */
        vmulsd  %xmm13, %xmm5, %xmm5       /* k+ */

        vsubsd  %xmm5, %xmm4, %xmm5        /* q+ - k+ */
        vmaxsd  %xmm12, %xmm5, %xmm5       /* e+ */

        /* ---- store ---- */
        vmovsd  %xmm0, 0(%rdx)
        vmovsd  %xmm1, 8(%rdx)
        vmovsd  %xmm2, 16(%rdx)
        vmovsd  %xmm3, 24(%rdx)
        vmovsd  %xmm4, 32(%rdx)
        vmovsd  %xmm5, 40(%rdx)

        addq    $48, %rsi
        addq    $48, %rdx
        addq    $40, %rcx
        decq    %rdi
        jne     .Lloop

.Ldone:
        ret
        .cfi_endproc
        .size   spark_rkupdate, .-spark_rkupdate
        .section        .note.GNU-stack,"",@progbits
