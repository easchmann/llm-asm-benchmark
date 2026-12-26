# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)
#
# System V AMD64 args:
#   n         -> rdi
#   s0        -> rsi
#   s         -> rdx
#   flux      -> rcx
#   dt        -> xmm0
#   dx        -> xmm1
#   c1 (a)    -> xmm2
#   c2 (b)    -> xmm3
#   c3        -> xmm4
#   smalldens -> xmm5
#   smalle    -> xmm6
#
# State cell layout (6 doubles): rho, vx, vy, vz, q (total e / mass), e (internal)
# Flux face layout (5 doubles): mass, x-mom, y-mom, z-mom, energy
#
# Per cell i (theta = c3*dt):
#   U^0 = (rho0, rho0*vx0, rho0*vy0, rho0*vz0, rho0*q0)      from s0
#   U^s = (rho_s, rho_s*vx_s, rho_s*vy_s, rho_s*vz_s, rho_s*q_s) from s
#   (DF)_w = ((F+)_w - (F-)_w)/dx  for all 5 components
#   U~   = a*U^0 + b*U^s - theta*DF
#   rho+ = max(U~rho, smalldens)
#   u+   = U~mom / rho+          (all three velocity components)
#   q+   = max(smalle, U~E / rho+)
#   k+   = 0.5 * |u+|^2          (full magnitude: x, y, z)
#   e+   = max(smalle, q+ - k+)
#   s[6i] = {rho+, ux+, uy+, uz+, q+, e+}

        .text
        .globl  spark_rkupdate
        .type   spark_rkupdate, @function

spark_rkupdate:
        test    %rdi, %rdi
        je      .Ldone

        /* stash scalars out of the argument registers */
        vmovapd %xmm2,  %xmm8           /* a         = c1        */
        vmovapd %xmm3,  %xmm9           /* b         = c2        */
        vmulsd  %xmm0,  %xmm4,  %xmm10  /* theta     = c3 * dt   */
        vmovapd %xmm1,  %xmm11          /* dx                    */
        vmovapd %xmm5,  %xmm12          /* smalldens             */
        vmovapd %xmm6,  %xmm13          /* smalle                */
        vmovsd  .Lhalf(%rip), %xmm15    /* 0.5                   */

.Lloop:
        /* ---------------- U~_mass ---------------- */
        vmovsd  (%rsi), %xmm0           /* rho0                        */
        vmulsd  %xmm8,  %xmm0,  %xmm0   /* a * rho0                    */
        vmovsd  (%rdx), %xmm1           /* rho_s                       */
        vmulsd  %xmm9,  %xmm1,  %xmm1   /* b * rho_s                   */
        vaddsd  %xmm1,  %xmm0,  %xmm0   /* a*rho0 + b*rhos             */
        vmovsd  40(%rcx), %xmm1         /* (F+)_mass  = flux[5*(i+1)+0] */
        vsubsd  (%rcx), %xmm1,  %xmm1   /* (F+)_mass - (F-)_mass       */
        vdivsd  %xmm11, %xmm1,  %xmm1   /* / dx                        */
        vmulsd  %xmm10, %xmm1,  %xmm1   /* * theta                     */
        vsubsd  %xmm1,  %xmm0,  %xmm0   /* U~_rho                      */

        /* ---------------- U~_x-momentum ---------------- */
        vmovsd  (%rsi), %xmm1           /* rho0                        */
        vmulsd  8(%rsi), %xmm1, %xmm1   /* rho0 * vx0                  */
        vmulsd  %xmm8,  %xmm1,  %xmm1   /* a * (rho0*vx0)              */
        vmovsd  (%rdx), %xmm2           /* rho_s                       */
        vmulsd  8(%rdx), %xmm2, %xmm2   /* rho_s * vx_s                */
        vmulsd  %xmm9,  %xmm2,  %xmm2   /* b * (rho_s*vx_s)            */
        vaddsd  %xmm2,  %xmm1,  %xmm1
        vmovsd  48(%rcx), %xmm2         /* (F+)_xmom = flux[5*(i+1)+1]  */
        vsubsd  8(%rcx), %xmm2, %xmm2   /* (F+)_xmom - (F-)_xmom       */
        vdivsd  %xmm11, %xmm2,  %xmm2
        vmulsd  %xmm10, %xmm2,  %xmm2
        vsubsd  %xmm2,  %xmm1,  %xmm1   /* U~_mx                       */

        /* ---------------- U~_y-momentum ---------------- */
        vmovsd  (%rsi), %xmm2           /* rho0                        */
        vmulsd  16(%rsi), %xmm2, %xmm2  /* rho0 * vy0                  */
        vmulsd  %xmm8,  %xmm2,  %xmm2   /* a * (rho0*vy0)              */
        vmovsd  (%rdx), %xmm3           /* rho_s                       */
        vmulsd  16(%rdx), %xmm3, %xmm3  /* rho_s * vy_s                */
        vmulsd  %xmm9,  %xmm3,  %xmm3   /* b * (rho_s*vy_s)            */
        vaddsd  %xmm3,  %xmm2,  %xmm2
        vmovsd  56(%rcx), %xmm3         /* (F+)_ymom = flux[5*(i+1)+2]  */
        vsubsd  16(%rcx), %xmm3, %xmm3  /* (F+)_ymom - (F-)_ymom       */
        vdivsd  %xmm11, %xmm3,  %xmm3
        vmulsd  %xmm10, %xmm3,  %xmm3
        vsubsd  %xmm3,  %xmm2,  %xmm2   /* U~_my                       */

        /* ---------------- U~_z-momentum ---------------- */
        vmovsd  (%rsi), %xmm3           /* rho0                        */
        vmulsd  24(%rsi), %xmm3, %xmm3  /* rho0 * vz0                  */
        vmulsd  %xmm8,  %xmm3,  %xmm3   /* a * (rho0*vz0)              */
        vmovsd  (%rdx), %xmm4           /* rho_s                       */
        vmulsd  24(%rdx), %xmm4, %xmm4  /* rho_s * vz_s                */
        vmulsd  %xmm9,  %xmm4,  %xmm4   /* b * (rho_s*vz_s)            */
        vaddsd  %xmm4,  %xmm3,  %xmm3
        vmovsd  64(%rcx), %xmm4         /* (F+)_zmom = flux[5*(i+1)+3]  */
        vsubsd  24(%rcx), %xmm4, %xmm4  /* (F+)_zmom - (F-)_zmom       */
        vdivsd  %xmm11, %xmm4,  %xmm4
        vmulsd  %xmm10, %xmm4,  %xmm4
        vsubsd  %xmm4,  %xmm3,  %xmm3   /* U~_mz                       */

        /* ---------------- U~_energy ---------------- */
        vmovsd  (%rsi), %xmm4           /* rho0                        */
        vmulsd  32(%rsi), %xmm4, %xmm4  /* rho0 * q0                   */
        vmulsd  %xmm8,  %xmm4,  %xmm4   /* a * (rho0*q0)               */
        vmovsd  (%rdx), %xmm5           /* rho_s                       */
        vmulsd  32(%rdx), %xmm5, %xmm5  /* rho_s * q_s                 */
        vmulsd  %xmm9,  %xmm5,  %xmm5   /* b * (rho_s*q_s)             */
        vaddsd  %xmm5,  %xmm4,  %xmm4
        vmovsd  72(%rcx), %xmm5         /* (F+)_energy = flux[5*(i+1)+4] */
        vsubsd  32(%rcx), %xmm5, %xmm5  /* (F+)_E - (F-)_E             */
        vdivsd  %xmm11, %xmm5,  %xmm5
        vmulsd  %xmm10, %xmm5,  %xmm5
        vsubsd  %xmm5,  %xmm4,  %xmm4   /* U~_E                        */

        /* ---------------- positivity fixups ---------------- */
        /* U~_rho in xmm0, U~_mx in xmm1, U~_my in xmm2, U~_mz in xmm3,
           U~_E   in xmm4                                              */
        vmaxsd  %xmm12, %xmm0,  %xmm0   /* rho+ = max(U~_rho, smalldens) */
        vdivsd  %xmm0,  %xmm1,  %xmm1   /* ux+  = U~_mx / rho+         */
        vdivsd  %xmm0,  %xmm2,  %xmm2   /* uy+  = U~_my / rho+         */
        vdivsd  %xmm0,  %xmm3,  %xmm3   /* uz+  = U~_mz / rho+         */
        vdivsd  %xmm0,  %xmm4,  %xmm4   /*       U~_E / rho+           */
        vmaxsd  %xmm13, %xmm4,  %xmm4   /* q+   = max(smalle, U~_E/rho+) */
        vmulsd  %xmm1,  %xmm1,  %xmm5   /* ux+^2                       */
        vmulsd  %xmm2,  %xmm2,  %xmm6   /* uy+^2                       */
        vaddsd  %xmm6,  %xmm5,  %xmm5
        vmulsd  %xmm3,  %xmm3,  %xmm6   /* uz+^2                       */
        vaddsd  %xmm6,  %xmm5,  %xmm5   /* |u+|^2                      */
        vmulsd  %xmm15, %xmm5,  %xmm5   /* k+   = 0.5 * |u+|^2         */
        vsubsd  %xmm5,  %xmm4,  %xmm7   /* q+ - k+                     */
        vmaxsd  %xmm13, %xmm7,  %xmm7   /* e+   = max(smalle, q+ - k+) */

        /* ---------------- store back into s ---------------- */
        vmovsd  %xmm0,  (%rdx)          /* density                     */
        vmovsd  %xmm1,  8(%rdx)         /* x-velocity                  */
        vmovsd  %xmm2,  16(%rdx)        /* y-velocity                  */
        vmovsd  %xmm3,  24(%rdx)        /* z-velocity                  */
        vmovsd  %xmm4,  32(%rdx)        /* total energy per unit mass  */
        vmovsd  %xmm7,  40(%rdx)        /* internal energy per unit mass */

        add     $48,    %rsi
        add     $48,    %rdx
        add     $40,    %rcx
        dec     %rdi
        jnz     .Lloop

.Ldone:
        ret

        .size   spark_rkupdate, .-spark_rkupdate

        .section .rodata
        .align  8
.Lhalf:
        .double 0.5
