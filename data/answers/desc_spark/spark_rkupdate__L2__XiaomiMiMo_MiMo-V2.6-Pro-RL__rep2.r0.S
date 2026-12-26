/*
 * void spark_rkupdate(long n, const double *s0, double *s,
 *                     const double *flux,
 *                     double dt, double dx,
 *                     double c1, double c2, double c3,
 *                     double smalldens, double smalle);
 *
 * System V AMD64 ABI (Linux):
 *   rdi = n, rsi = s0, rdx = s, rcx = flux
 *   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
 *   xmm5 = smalldens, xmm6 = smalle
 *
 * With theta = c3*dt and (per cell i)
 *   U^r = (rho^r, rho^r*vx^r, rho^r*vy^r, rho^r*vz^r, rho^r*q^r),
 *   (DF) = (flux[i+1] - flux[i]) / dx,
 *   U = c1*U^0 + c2*U^s + theta*(-DF) = (rho~, m~, E~),
 *   rho+ = max(rho~, smalldens),  u+ = m~/rho+,
 *   q+   = max(smalle, E~/rho+),  k+ = 0.5*|u+|^2,
 *   e+   = max(smalle, q+ - k+).
 *
 * Register map inside the loop:
 *   ymm0  = (rho+, ux+, uy+, uz+)   (scalar "U" vector)
 *   ymm1  = rho+ broadcast
 *   ymm2  = scratch
 *   ymm3  = scratch
 *   ymm4  = F^-
 *   ymm7  = scratch
 *   xmm8  = E~ / q+
 *   xmm9  = scratch
 *   xmm10 = 0.5
 *   xmm5  = smalldens, xmm6 = smalle (function arguments, never clobbered)
 *   ymm12 = c1, ymm13 = c2, ymm14 = -theta/dx
 *
 * Uses only AVX / SSE2 compatible instructions, no calls, no callee
 * saved registers.
 */
    .text
    .p2align 4
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function
spark_rkupdate:
    /* ---------- constants ---------- */
    vmulsd  %xmm4, %xmm0, %xmm0                 /* c3 * dt            (theta)      */
    vdivsd  %xmm1, %xmm0, %xmm0                 /* theta / dx                       */
    vxorpd  %xmm7, %xmm7, %xmm7                 /* 0.0                              */
    vsubsd  %xmm0, %xmm7, %xmm0                 /* -theta/dx                        */

    vmovddup %xmm2, %xmm2                       /* (c1, c1)                        */
    vinsertf128 $1, %xmm2, %ymm2, %ymm12        /* ymm12 = (c1,c1,c1,c1)           */
    vmovddup %xmm3, %xmm3
    vinsertf128 $1, %xmm3, %ymm3, %ymm13        /* ymm13 = (c2,c2,c2,c2)           */
    vmovddup %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm14        /* ymm14 = (-theta/dx) x 4         */

    vmovsd  .Lhalf(%rip), %xmm10                /* xmm10 = 0.5                     */

    testq   %rdi, %rdi
    jle     .Ldone

    .p2align 4
.Lloop:
    /* ---------- U^0 = (rho0, rho0*vx0, rho0*vy0, rho0*vz0) ---------- */
    vmovupd (%rsi), %ymm0                       /* (rho0, vx0, vy0, vz0)          */
    vbroadcastsd (%rsi), %ymm1                  /* rho0 x 4                       */
    vmulpd  %ymm1, %ymm0, %ymm0                 /* (rho0^2, rho0*vx0, ...)        */
    vblendpd $1, %ymm1, %ymm0, %ymm0            /* (rho0, rho0*vx0, rho0*vy0,
                                                    rho0*vz0)                    */

    /* ---------- U^s = (rhos, rhos*vxs, rhos*vys, rhos*vzs) ---------- */
    vmovupd (%rdx), %ymm2
    vbroadcastsd (%rdx), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vblendpd $1, %ymm3, %ymm2, %ymm2

    /* ---------- (-theta/dx) * (F^+ - F^-) ---------- */
    vmovupd 40(%rcx), %ymm7                     /* F^+ = flux through face i+1    */
    vmovupd (%rcx), %ymm4                       /* F^- = flux through face i      */
    vsubpd  %ymm4, %ymm7, %ymm7                 /* F^+ - F^-                      */
    vmulpd  %ymm14, %ymm7, %ymm7                /* -theta/dx * (F^+ - F^-)        */

    /* ---------- U = a*U^0 + b*U^s + theta*(-DF) ---------- */
    vmulpd  %ymm12, %ymm0, %ymm0                /* c1 * U^0                       */
    vmulpd  %ymm13, %ymm2, %ymm2                /* c2 * U^s                       */
    vaddpd  %ymm2, %ymm0, %ymm0                 /* c1*U^0 + c2*U^s                */
    vaddpd  %ymm7, %ymm0, %ymm0                 /* (rho~, mx~, my~, mz~)          */

    /* ---------- E~ (5th conservative component) ---------- */
    vmovsd  32(%rsi), %xmm8                     /* q0                             */
    vmulsd  (%rsi), %xmm8, %xmm8                /* rho0 * q0                      */
    vmulsd  %xmm12, %xmm8, %xmm8                /* c1 * (rho0*q0)                 */
    vmovsd  32(%rdx), %xmm9                     /* qs                             */
    vmulsd  (%rdx), %xmm9, %xmm9                /* rhos * qs                      */
    vmulsd  %xmm13, %xmm9, %xmm9                /* c2 * (rhos*qs)                 */
    vaddsd  %xmm9, %xmm8, %xmm8                 /* c1*U^0_e + c2*U^s_e            */
    vmovsd  72(%rcx), %xmm9                     /* F^+_energy                     */
    vsubsd  32(%rcx), %xmm9, %xmm9              /* F^+_energy - F^-_energy        */
    vmulsd  %xmm14, %xmm9, %xmm9                /* -theta/dx * (F^+ - F^-)_energy */
    vaddsd  %xmm9, %xmm8, %xmm8                 /* E~                             */

    /* ---------- rho+ = max(rho~, smalldens) ---------- */
    vextractf128 $0, %ymm0, %xmm1               /* (rho~, mx~)                    */
    vmaxsd  %xmm5, %xmm1, %xmm1                 /* rho+                           */
    vmovddup %xmm1, %xmm1                       /* (rho+, rho+)                   */
    vinsertf128 $1, %xmm1, %ymm1, %ymm1         /* ymm1 = rho+ x 4                */

    /* ---------- u+ = m~/rho+ , q+ = max(smalle, E~/rho+) ---------- */
    vdivpd  %ymm1, %ymm0, %ymm0                 /* lane 0 unused, lanes 1..3 = u+ */
    vblendpd $1, %ymm1, %ymm0, %ymm0            /* (rho+, ux+, uy+, uz+)          */
    vdivsd  %xmm1, %xmm8, %xmm8                 /* E~ / rho+   (xmm1[0] = rho+)   */
    vmaxsd  %xmm6, %xmm8, %xmm8                 /* q+                             */

    /* ---------- k+ = 0.5*(ux^2 + uy^2 + uz^2) ---------- */
    vxorpd  %ymm2, %ymm2, %ymm2                 /* zero vector                    */
    vblendpd $1, %ymm2, %ymm0, %ymm3            /* (0, ux+, uy+, uz+)             */
    vmulpd  %ymm3, %ymm3, %ymm3                 /* (0, ux^2, uy^2, uz^2)          */
    vextractf128 $1, %ymm3, %xmm2               /* (uy^2, uz^2)                   */
    vaddpd  %xmm2, %xmm3, %xmm3                 /* (uy^2, ux^2 + uz^2)            */
    vshufpd $1, %xmm3, %xmm3, %xmm2             /* (ux^2 + uz^2, uy^2)            */
    vaddsd  %xmm3, %xmm2, %xmm2                 /* ux^2 + uy^2 + uz^2             */
    vmulsd  %xmm10, %xmm2, %xmm2                /* k+                             */

    /* ---------- e+ = max(smalle, q+ - k+) ---------- */
    vsubsd  %xmm2, %xmm8, %xmm9                 /* q+ - k+                        */
    vmaxsd  %xmm6, %xmm9, %xmm9                 /* e+                             */

    /* ---------- store (rho+, u+, q+, e+) into s ---------- */
    vmovupd %ymm0, (%rdx)                       /* density + velocities           */
    vmovsd  %xmm8, 32(%rdx)                     /* q+                             */
    vmovsd  %xmm9, 40(%rdx)                     /* e+                             */

    /* ---------- next cell ---------- */
    addq    $48, %rsi                           /* 6 doubles per cell             */
    addq    $48, %rdx
    addq    $40, %rcx                           /* 5 doubles per face             */
    decq    %rdi
    jnz     .Lloop

.Ldone:
    vzeroupper
    ret
    .size   spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5
