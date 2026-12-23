/*
 * void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
 *                     double dt, double dx, double c1, double c2, double c3,
 *                     double smalldens, double smalle)
 *
 * System V AMD64 args:
 *   rdi  = n
 *   rsi  = s0
 *   rdx  = s
 *   rcx  = flux
 *   xmm0 = dt
 *   xmm1 = dx
 *   xmm2 = c1   (a)
 *   xmm3 = c2   (b)
 *   xmm4 = c3   (c, theta = c3*dt)
 *   xmm5 = smalldens
 *   xmm6 = smalle
 *
 * Per cell i:
 *   U0_w = rho0 * v0_w      (from s0, incl. U0_0 = rho0, energy = rho0*q0)
 *   Us_w = rhos * vs_w      (from s,  incl. Us_0 = rhos, energy = rhos*qs)
 *   DF_w = (F+_w - F-_w)/dx (F- = flux face i, F+ = flux face i+1)
 *   U_w  = a*U0_w + b*Us_w - theta*DF_w
 *   rho+ = max(U_0, smalldens)
 *   u+   = m~ / rho+
 *   q+   = max(smalle, E~ / rho+)
 *   k+   = 0.5*(ux^2+uy^2+uz^2)
 *   e+   = max(smalle, q+ - k+)
 */

    .text
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function

spark_rkupdate:
    /* Establish scalar constants. */
    vmulsd  %xmm4, %xmm0, %xmm8         /* xmm8  = theta = c3 * dt        */
    vmovapd %xmm2, %xmm12               /* xmm12 = a    = c1              */
    vmovapd %xmm3, %xmm13               /* xmm13 = b    = c2              */
    vmovapd %xmm1, %xmm11               /* xmm11 = dx                      */
    vmovapd %xmm5, %xmm9                /* xmm9  = rho_min (smalldens)     */
    vmovapd %xmm6, %xmm10               /* xmm10 = e_min  (smalle)         */
    vmovsd  .Lhalf(%rip), %xmm15        /* xmm15 = 0.5                     */

    /* Per-cell pointers: r8 -> s0 cell, r9 -> s cell, r10 -> flux face i. */
    movq    %rsi, %r8
    movq    %rdx, %r9
    movq    %rcx, %r10

.Lloop:
    /* Precompute A0 = a*rho0 and Bs = b*rhos. */
    vmovsd  (%r8), %xmm0                /* xmm0 = rho0                     */
    vmulsd  %xmm0, %xmm12, %xmm1        /* xmm1 = A0 = a * rho0            */
    vmulsd  (%r9), %xmm13, %xmm3        /* xmm3 = Bs = b * rhos            */

    /* ---------------- density component ---------------- */
    vaddsd  %xmm1, %xmm3, %xmm4         /* a*rho0 + b*rhos                 */
    vmovsd  40(%r10), %xmm5             /* F+ (mass flux, face i+1)        */
    vsubsd  (%r10), %xmm5, %xmm5        /* dF = F+ - F-                    */
    vdivsd  %xmm11, %xmm5, %xmm5        /* dF / dx                         */
    vmulsd  %xmm8, %xmm5, %xmm5         /* theta * dF                      */
    vsubsd  %xmm5, %xmm4, %xmm6         /* rho~                            */
    vmaxsd  %xmm9, %xmm6, %xmm0         /* rho+ = max(rho~, smalldens)     */
    vmovsd  %xmm0, (%r9)                /* s[i].rho = rho+                 */

    /* ---------------- x-velocity ---------------- */
    vmulsd  8(%r8), %xmm1, %xmm4        /* A0 * vx0                        */
    vmulsd  8(%r9), %xmm3, %xmm5        /* Bs * vxs                        */
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  48(%r10), %xmm5             /* F+ (x-momentum, face i+1)       */
    vsubsd  8(%r10), %xmm5, %xmm5       /* dF = F+ - F-                    */
    vdivsd  %xmm11, %xmm5, %xmm5
    vmulsd  %xmm8, %xmm5, %xmm5
    vsubsd  %xmm5, %xmm4, %xmm6         /* m~x                             */
    vdivsd  %xmm0, %xmm6, %xmm6         /* ux = m~ / rho+                  */
    vmovsd  %xmm6, 8(%r9)               /* s[i].vx = ux                    */
    vmulsd  %xmm6, %xmm6, %xmm5         /* kacc = ux^2                     */

    /* ---------------- y-velocity ---------------- */
    vmulsd  16(%r8), %xmm1, %xmm4       /* A0 * vy0                        */
    vmulsd  16(%r9), %xmm3, %xmm2       /* Bs * vys                        */
    vaddsd  %xmm2, %xmm4, %xmm4
    vmovsd  56(%r10), %xmm2             /* F+ (y-momentum, face i+1)       */
    vsubsd  16(%r10), %xmm2, %xmm2
    vdivsd  %xmm11, %xmm2, %xmm2
    vmulsd  %xmm8, %xmm2, %xmm2
    vsubsd  %xmm2, %xmm4, %xmm7         /* m~y                             */
    vdivsd  %xmm0, %xmm7, %xmm7         /* uy = m~ / rho+                  */
    vmovsd  %xmm7, 16(%r9)              /* s[i].vy = uy                    */
    vmulsd  %xmm7, %xmm7, %xmm2         /* uy^2                            */
    vaddsd  %xmm2, %xmm5, %xmm5         /* kacc += uy^2                    */

    /* ---------------- z-velocity ---------------- */
    vmulsd  24(%r8), %xmm1, %xmm4       /* A0 * vz0                        */
    vmulsd  24(%r9), %xmm3, %xmm2       /* Bs * vzs                        */
    vaddsd  %xmm2, %xmm4, %xmm4
    vmovsd  64(%r10), %xmm2             /* F+ (z-momentum, face i+1)       */
    vsubsd  24(%r10), %xmm2, %xmm2
    vdivsd  %xmm11, %xmm2, %xmm2
    vmulsd  %xmm8, %xmm2, %xmm2
    vsubsd  %xmm2, %xmm4, %xmm6         /* m~z                             */
    vdivsd  %xmm0, %xmm6, %xmm6         /* uz = m~ / rho+                  */
    vmovsd  %xmm6, 24(%r9)              /* s[i].vz = uz                    */
    vmulsd  %xmm6, %xmm6, %xmm2         /* uz^2                            */
    vaddsd  %xmm2, %xmm5, %xmm5         /* kacc += uz^2                    */
    vmulsd  %xmm15, %xmm5, %xmm5        /* k+ = 0.5 * (ux^2+uy^2+uz^2)     */

    /* ---------------- total energy ---------------- */
    vmulsd  32(%r8), %xmm1, %xmm4       /* A0 * q0   (s0 total e / mass)   */
    vmulsd  32(%r9), %xmm3, %xmm2       /* Bs * qs   (s  total e / mass)   */
    vaddsd  %xmm2, %xmm4, %xmm4
    vmovsd  72(%r10), %xmm2             /* F+ (energy, face i+1)           */
    vsubsd  32(%r10), %xmm2, %xmm2
    vdivsd  %xmm11, %xmm2, %xmm2
    vmulsd  %xmm8, %xmm2, %xmm2
    vsubsd  %xmm2, %xmm4, %xmm4         /* E~                              */
    vdivsd  %xmm0, %xmm4, %xmm4         /* E~ / rho+                       */
    vmaxsd  %xmm10, %xmm4, %xmm4        /* q+ = max(smalle, E~/rho+)       */
    vmovsd  %xmm4, 32(%r9)              /* s[i].q = q+                     */

    vsubsd  %xmm5, %xmm4, %xmm6         /* q+ - k+                         */
    vmaxsd  %xmm10, %xmm6, %xmm6        /* e+ = max(smalle, q+ - k+)       */
    vmovsd  %xmm6, 40(%r9)              /* s[i].e = e+                     */

    /* Advance to next cell / face pair. */
    addq    $48, %r8                    /* s0: 6 doubles per cell          */
    addq    $48, %r9                    /* s : 6 doubles per cell          */
    addq    $40, %r10                   /* flux: 5 doubles per face        */
    decq    %rdi
    jne     .Lloop
    ret

    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5
