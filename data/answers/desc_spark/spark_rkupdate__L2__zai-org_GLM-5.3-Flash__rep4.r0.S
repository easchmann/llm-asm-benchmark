# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)
#
# System V AMD64 args:
#   n        -> rdi
#   s0       -> rsi
#   s        -> rdx
#   flux     -> rcx
#   dt       -> xmm0
#   dx       -> xmm1
#   c1 (a)   -> xmm2
#   c2 (b)   -> xmm3
#   c3       -> xmm4
#   smalldens-> xmm5
#   smalle   -> xmm6
#
# State cell layout (6 doubles): rho, vx, vy, vz, q (total e / mass), e (internal)
# Flux face layout (5 doubles): mass, x-mom, y-mom, z-mom, energy
#
# Per cell i:
#   U^0   = (rho0, rho0*vx0, rho0*q0)                       from s0
#   U^s   = (rho_s, rho_s*vx_s, rho_s*q_s)                  from s
#   (DF)_w = ((F+)_w - (F-)_w)/dx   (components: mass, x-mom, energy)
#   U~    = a*U^0 + b*U^s - theta*DF,  theta = c3*dt
#   rho+  = max(U~_rho, smalldens)
#   u+    = U~_mom / rho+
#   q+    = max(smalle, U~_E / rho+)
#   k+    = 0.5 * u+^2
#   e+    = max(smalle, q+ - k+)
#   s[6i] = {rho+, u+, (vy,vz untouched), q+, e+}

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
        vmovsd  (%rsi), %xmm0           /* rho0                       */
        vmulsd  %xmm8,  %xmm0,  %xmm0   /* a * rho0                   */
        vmovsd  (%rdx), %xmm1           /* rho_s                      */
        vmulsd  %xmm9,  %xmm1,  %xmm1   /* b * rho_s                  */
        vaddsd  %xmm1,  %xmm0,  %xmm0   /* a*rho0 + b*rhos            */
        vmovsd  40(%rcx), %xmm1         /* (F+)_mass  = flux[5*(i+1)+0] */
        vsubsd  (%rcx), %xmm1,  %xmm1   /* (F+)_mass - (F-)_mass      */
        vdivsd  %xmm11, %xmm1,  %xmm1   /* / dx                       */
        vmulsd  %xmm10, %xmm1,  %xmm1   /* * theta                    */
        vsubsd  %xmm1,  %xmm0,  %xmm0   /* U~_rho                     */

        /* ---------------- U~_x-momentum ---------------- */
        vmovsd  (%rsi), %xmm1           /* rho0                       */
        vmulsd  8(%rsi), %xmm1, %xmm1   /* rho0 * vx0                 */
        vmulsd  %xmm8,  %xmm1,  %xmm1   /* a * (rho0*vx0)             */
        vmovsd  (%rdx), %xmm2           /* rho_s                      */
        vmulsd  8(%rdx), %xmm2, %xmm2   /* rho_s * vx_s               */
        vmulsd  %xmm9,  %xmm2,  %xmm2   /* b * (rho_s*vx_s)           */
        vaddsd  %xmm2,  %xmm1,  %xmm1
        vmovsd  48(%rcx), %xmm2         /* (F+)_xmom = flux[5*(i+1)+1] */
        vsubsd  8(%rcx), %xmm2, %xmm2   /* (F+)_xmom - (F-)_xmom      */
        vdivsd  %xmm11, %xmm2,  %xmm2
        vmulsd  %xmm10, %xmm2,  %xmm2
        vsubsd  %xmm2,  %xmm1,  %xmm1   /* U~_mom                     */

        /* ---------------- U~_energy ---------------- */
        vmovsd  (%rsi), %xmm2           /* rho0                       */
        vmulsd  32(%rsi), %xmm2, %xmm2  /* rho0 * q0                  */
        vmulsd  %xmm8,  %xmm2,  %xmm2   /* a * (rho0*q0)              */
        vmovsd  (%rdx), %xmm3           /* rho_s                      */
        vmulsd  32(%rdx), %xmm3, %xmm3  /* rho_s * q_s                */
        vmulsd  %xmm9,  %xmm3,  %xmm3   /* b * (rho_s*q_s)            */
        vaddsd  %xmm3,  %xmm2,  %xmm2
        vmovsd  72(%rcx), %xmm3         /* (F+)_energy = flux[5*(i+1)+4] */
        vsubsd  32(%rcx), %xmm3, %xmm3  /* (F+)_E - (F-)_E            */
        vdivsd  %xmm11, %xmm3,  %xmm3
        vmulsd  %xmm10, %xmm3,  %xmm3
        vsubsd  %xmm3,  %xmm2,  %xmm2   /* U~_E                       */

        /* ---------------- positivity fixups ---------------- */
        vmaxsd  %xmm12, %xmm0,  %xmm0   /* rho+ = max(U~_rho, smalldens) */
        vdivsd  %xmm0,  %xmm1,  %xmm1   /* u+   = U~_mom / rho+       */
        vdivsd  %xmm0,  %xmm2,  %xmm4   /*        U~_E / rho+         */
        vmaxsd  %xmm13, %xmm4,  %xmm4   /* q+   = max(smalle, U~_E/rho+) */
        vmovsd  %xmm1,  %xmm5           /* save u+                    */
        vmulsd  %xmm1,  %xmm1,  %xmm1   /* u+^2                       */
        vmulsd  %xmm15, %xmm1,  %xmm1   /* k+   = 0.5 * u+^2          */
        vsubsd  %xmm1,  %xmm4,  %xmm2   /* q+ - k+                    */
        vmaxsd  %xmm13, %xmm2,  %xmm2   /* e+   = max(smalle, q+ - k+) */

        /* ---------------- store back into s ---------------- */
        vmovsd  %xmm0,  (%rdx)          /* density                    */
        vmovsd  %xmm5,  8(%rdx)         /* x-velocity                 */
        vmovsd  %xmm4,  32(%rdx)        /* total energy per unit mass */
        vmovsd  %xmm2,  40(%rdx)        /* internal energy per unit mass */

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
