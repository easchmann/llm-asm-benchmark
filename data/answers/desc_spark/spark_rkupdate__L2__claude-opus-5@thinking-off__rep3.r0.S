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
 */

        .text
        .globl  spark_rkupdate
        .type   spark_rkupdate, @function
spark_rkupdate:
        .cfi_startproc

        testq   %rdi, %rdi
        jle     .Ldone

        /* g = c3 * dt / dx   (theta/dx, applied to -(F+ - F-)) */
        vmulsd  %xmm0, %xmm4, %xmm7        /* xmm7 = c3*dt = theta        */
        vdivsd  %xmm1, %xmm7, %xmm7        /* xmm7 = theta/dx = g         */

        /* Broadcast the loop-invariant scalars into full ymm/xmm lanes so
         * both the scalar and the packed (2-wide) parts of the body can
         * use them directly. */
        vmovddup %xmm2, %xmm8              /* xmm8  = {a, a}              */
        vmovddup %xmm3, %xmm9              /* xmm9  = {b, b}              */
        vmovddup %xmm7, %xmm10             /* xmm10 = {g, g}              */
        vmovddup %xmm5, %xmm11             /* xmm11 = {smalldens, ...}    */
        vmovddup %xmm6, %xmm12             /* xmm12 = {smalle, ...}       */

        vxorpd  %xmm13, %xmm13, %xmm13     /* 0.0, used for the 3rd lane  */

        /* Half, for the kinetic energy term. */
        movq    $0x3fe0000000000000, %rax  /* 0.5 */
        vmovq   %rax, %xmm14
        vmovddup %xmm14, %xmm14            /* {0.5, 0.5} */

        xorl    %r8d, %r8d                 /* i = 0 */

        /* Pointers walked incrementally:
         *   r9  = &s0[6*i]
         *   r10 = &s[6*i]
         *   r11 = &flux[5*i]   (left face of cell i; right face is +40)
         */
        movq    %rsi, %r9
        movq    %rdx, %r10
        movq    %rcx, %r11

        .p2align 4
.Lloop:
        /* ---------------- load fluxes and form dF = F+ - F- ------------ */
        /* mass + momx as a pair, momy + momz as a pair, energy scalar. */
        vmovupd 0(%r11), %xmm0             /* F-: {mass, momx}            */
        vmovupd 16(%r11), %xmm1            /* F-: {momy, momz}            */
        vmovsd  32(%r11), %xmm2            /* F-: energy                  */

        vsubpd  %xmm0, %xmm13, %xmm0       /* placeholder-free: see below  */
        vmovupd 40(%r11), %xmm15           /* F+: {mass, momx}            */
        vaddpd  %xmm0, %xmm15, %xmm0       /* xmm0 = F+ - F- (mass, momx) */

        vsubpd  %xmm1, %xmm13, %xmm1
        vmovupd 56(%r11), %xmm15           /* F+: {momy, momz}            */
        vaddpd  %xmm1, %xmm15, %xmm1       /* xmm1 = F+ - F- (momy, momz) */

        vsubsd  %xmm2, %xmm13, %xmm2
        vaddsd  72(%r11), %xmm2, %xmm2     /* xmm2 = F+ - F- (energy)     */

        /* ------------------- conservative vector U^0 ------------------- */
        /* U0 = (rho0, rho0*vx0, rho0*vy0, rho0*vz0, rho0*q0)             */
        vmovsd  0(%r9), %xmm3              /* rho0                        */
        vmovddup %xmm3, %xmm4              /* {rho0, rho0}                */

        vmovupd 8(%r9), %xmm5              /* {vx0, vy0}                  */
        vmulpd  %xmm4, %xmm5, %xmm5        /* {rho0*vx0, rho0*vy0}        */
        vmovsd  24(%r9), %xmm6             /* vz0                         */
        vmulsd  %xmm3, %xmm6, %xmm6        /* rho0*vz0                    */
        vmovsd  32(%r9), %xmm7             /* q0                          */
        vmulsd  %xmm3, %xmm7, %xmm7        /* rho0*q0                     */

        /* Pack U0 the same way as the fluxes:
         *   xmm3 = {rho0, rho0*vx0}
         *   xmm5 = {rho0*vy0, rho0*vz0}
         *   xmm7 = rho0*q0
         */
        vunpcklpd %xmm5, %xmm3, %xmm3      /* {rho0, rho0*vx0}            */
        vunpckhpd %xmm6, %xmm5, %xmm5      /* {rho0*vy0, rho0*vz0}        */

        /* acc = a * U0 */
        vmulpd  %xmm8, %xmm3, %xmm3
        vmulpd  %xmm8, %xmm5, %xmm5
        vmulsd  %xmm8, %xmm7, %xmm7

        /* ------------------- conservative vector U^s ------------------- */
        vmovsd  0(%r10), %xmm4             /* rhos                        */
        vmovddup %xmm4, %xmm15             /* {rhos, rhos}                */

        vmovupd 8(%r10), %xmm6             /* {vxs, vys}                  */
        vmulpd  %xmm15, %xmm6, %xmm6       /* {rhos*vxs, rhos*vys}        */
        vmovsd  24(%r10), %xmm15           /* vzs                         */
        vmulsd  %xmm4, %xmm15, %xmm15      /* rhos*vzs                    */

        vunpcklpd %xmm6, %xmm4, %xmm4      /* {rhos, rhos*vxs}            */
        vunpckhpd %xmm15, %xmm6, %xmm6     /* {rhos*vys, rhos*vzs}        */

        /* acc += b * Us  (mass/momentum part) */
        vmulpd  %xmm9, %xmm4, %xmm4
        vaddpd  %xmm4, %xmm3, %xmm3
        vmulpd  %xmm9, %xmm6, %xmm6
        vaddpd  %xmm6, %xmm5, %xmm5

        /* energy part of Us needs rhos again (it was consumed above) */
        vmovsd  0(%r10), %xmm4             /* rhos                        */
        vmulsd  32(%r10), %xmm4, %xmm4     /* rhos*qs                     */
        vmulsd  %xmm9, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm7, %xmm7

        /* ------------------- subtract g * dF -------------------------- */
        vmulpd  %xmm10, %xmm0, %xmm0
        vsubpd  %xmm0, %xmm3, %xmm3        /* {rho~, mx~}                 */
        vmulpd  %xmm10, %xmm1, %xmm1
        vsubpd  %xmm1, %xmm5, %xmm5        /* {my~, mz~}                  */
        vmulsd  %xmm10, %xmm2, %xmm2
        vsubsd  %xmm2, %xmm7, %xmm7        /* E~                          */

        /* ------------------- floors and primitives -------------------- */
        /* rho+ = max(rho~, smalldens) */
        vmaxsd  %xmm11, %xmm3, %xmm0       /* xmm0 = rho+ (low lane)      */
        vmovddup %xmm0, %xmm1              /* {rho+, rho+}                */

        /* u+ = m~ / rho+ : m~ = {mx~ (high of xmm3), my~, mz~} */
        vunpckhpd %xmm3, %xmm3, %xmm2      /* {mx~, mx~}                  */
        vunpcklpd %xmm5, %xmm2, %xmm2      /* {mx~, my~}                  */
        vdivpd  %xmm1, %xmm2, %xmm2        /* {ux, uy}                    */
        vunpckhpd %xmm5, %xmm5, %xmm4      /* mz~                         */
        vdivsd  %xmm0, %xmm4, %xmm4        /* uz                          */

        /* q+ = max(smalle, E~ / rho+) */
        vdivsd  %xmm0, %xmm7, %xmm7
        vmaxsd  %xmm12, %xmm7, %xmm7       /* q+                          */

        /* k+ = 0.5 * (ux^2 + uy^2 + uz^2) */
        vmulpd  %xmm2, %xmm2, %xmm6        /* {ux^2, uy^2}                */
        vunpckhpd %xmm6, %xmm6, %xmm15     /* uy^2                        */
        vaddsd  %xmm15, %xmm6, %xmm6       /* ux^2 + uy^2                 */
        vmulsd  %xmm4, %xmm4, %xmm15       /* uz^2                        */
        vaddsd  %xmm15, %xmm6, %xmm6       /* |u|^2                       */
        vmulsd  %xmm14, %xmm6, %xmm6       /* k+                          */

        /* e+ = max(smalle, q+ - k+) */
        vsubsd  %xmm6, %xmm7, %xmm6
        vmaxsd  %xmm12, %xmm6, %xmm6       /* e+                          */

        /* ------------------- store (rho+, ux, uy, uz, q+, e+) --------- */
        vmovsd  %xmm0, 0(%r10)
        vmovupd %xmm2, 8(%r10)             /* ux, uy                      */
        vmovsd  %xmm4, 24(%r10)
        vmovsd  %xmm7, 32(%r10)
        vmovsd  %xmm6, 40(%r10)

        addq    $48, %r9
        addq    $48, %r10
        addq    $40, %r11
        incq    %r8
        cmpq    %rdi, %r8
        jl      .Lloop

.Ldone:
        vzeroupper
        ret
        .cfi_endproc
        .size   spark_rkupdate, .-spark_rkupdate
        .section        .note.GNU-stack,"",@progbits
