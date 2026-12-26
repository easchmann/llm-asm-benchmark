/*
 * spark_rkupdate
 *
 * void spark_rkupdate(long n, const double *s0, double *s,
 *                     const double *flux, double dt, double dx,
 *                     double c1, double c2, double c3,
 *                     double smalldens, double smalle)
 *
 * System V AMD64 calling convention:
 *   rdi = n, rsi = s0, rdx = s, rcx = flux
 *   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3
 *   xmm5 = smalldens, xmm6 = smalle
 *
 * For each cell i:
 *   U~ = c1*U0 + c2*Us - (c3*dt)*(F(i+1) - F(i))/dx
 *      = (rho~, mx~, my~, mz~, E~)
 *   rho+ = max(rho~, smalldens)
 *   u+   = m~ / rho+           (componentwise)
 *   q+   = max(smalle, E~ / rho+)
 *   k+   = 0.5*(ux^2 + uy^2 + uz^2)
 *   e+   = max(smalle, q+ - k+)
 *   s[i] = (rho+, ux+, uy+, uz+, q+, e+)
 *
 * Cell stride in s0/s is 48 bytes; face stride in flux is 40 bytes.
 */
    .text
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function
spark_rkupdate:
    testq   %rdi, %rdi
    jle     .Ldone

    /* Broadcast invariant constants once. */
    vmulsd  %xmm0, %xmm4, %xmm4        /* theta = c3*dt          */
    vbroadcastsd %xmm2, %ymm8          /* ymm8  = c1 x4          */
    vbroadcastsd %xmm3, %ymm9          /* ymm9  = c2 x4          */
    vbroadcastsd %xmm4, %ymm10         /* ymm10 = theta x4       */
    vbroadcastsd %xmm1, %ymm11         /* ymm11 = dx x4          */
    vmovsd  .LChalf(%rip), %xmm15      /* xmm15 = 0.5            */

    .p2align 4
.Lloop:
    /* ---- U0 = (rho0, rho0*vx0, rho0*vy0, rho0*vz0) ---- */
    vmovupd (%rsi), %ymm0              /* (rho0, vx0, vy0, vz0)  */
    vbroadcastsd (%rsi), %ymm1         /* rho0 x4                */
    vmulpd  %ymm1, %ymm0, %ymm0        /* (rho0^2, rho0*v...)    */
    vblendpd $1, %ymm1, %ymm0, %ymm0   /* lane0 <- rho0          */

    /* ---- Us = (rhos, rhos*vxs, rhos*vys, rhos*vzs) ---- */
    vmovupd (%rdx), %ymm2              /* (rhos, vxs, vys, vzs)  */
    vbroadcastsd (%rdx), %ymm3         /* rhos x4                */
    vmulpd  %ymm3, %ymm2, %ymm2
    vblendpd $1, %ymm3, %ymm2, %ymm2   /* lane0 <- rhos          */

    /* ---- DF = (F+ - F-)/dx, components 0..3 ---- */
    vmovupd 40(%rcx), %ymm4            /* F+                     */
    vsubpd  (%rcx), %ymm4, %ymm4       /* F+ - F-                */
    vdivpd  %ymm11, %ymm4, %ymm4       /* DF                     */

    /* ---- U~ = c1*U0 + c2*Us - theta*DF ---- */
    vmulpd  %ymm8, %ymm0, %ymm0        /* c1*U0                  */
    vmulpd  %ymm9, %ymm2, %ymm2        /* c2*Us                  */
    vaddpd  %ymm2, %ymm0, %ymm0        /* c1*U0 + c2*Us          */
    vmulpd  %ymm10, %ymm4, %ymm4       /* theta*DF               */
    vsubpd  %ymm4, %ymm0, %ymm0        /* (rho~, mx~, my~, mz~)  */

    /* ---- Energy component E~ (scalar) ---- */
    vmovsd  32(%rsi), %xmm1            /* q0                     */
    vmulsd  (%rsi), %xmm1, %xmm1       /* U0_E = rho0*q0         */
    vmovsd  32(%rdx), %xmm2            /* qs                     */
    vmulsd  (%rdx), %xmm2, %xmm2       /* Us_E = rhos*qs         */
    vmulsd  %xmm8, %xmm1, %xmm1        /* c1*U0_E                */
    vmulsd  %xmm9, %xmm2, %xmm2        /* c2*Us_E                */
    vaddsd  %xmm2, %xmm1, %xmm1        /* c1*U0_E + c2*Us_E      */
    vmovsd  72(%rcx), %xmm2            /* F+_E                   */
    vsubsd  32(%rcx), %xmm2, %xmm2     /* F+_E - F-_E            */
    vdivsd  %xmm11, %xmm2, %xmm2       /* DF_E                   */
    vmulsd  %xmm10, %xmm2, %xmm2       /* theta*DF_E             */
    vsubsd  %xmm2, %xmm1, %xmm1        /* E~                     */

    /* ---- rho+ = max(rho~, smalldens) ---- */
    vmaxsd  %xmm5, %xmm0, %xmm2        /* xmm2 = rho+            */
    vbroadcastsd %xmm2, %ymm3          /* rho+ x4                */

    /* ---- u+ = m~/rho+ ; store (rho+, ux+, uy+, uz+) ---- */
    vdivpd  %ymm3, %ymm0, %ymm4        /* (., ux+, uy+, uz+)     */
    vblendpd $1, %ymm3, %ymm4, %ymm4   /* lane0 <- rho+          */
    vmovupd %ymm4, (%rdx)              /* s[i].rho, vx, vy, vz   */

    /* ---- q+ = max(smalle, E~/rho+) ---- */
    vdivsd  %xmm2, %xmm1, %xmm1        /* E~ / rho+              */
    vmaxsd  %xmm6, %xmm1, %xmm1        /* q+                     */
    vmovsd  %xmm1, 32(%rdx)            /* s[i].q                 */

    /* ---- k+ = 0.5*(ux^2 + uy^2 + uz^2) ---- */
    vmulpd  %ymm4, %ymm4, %ymm7        /* (., ux^2, uy^2, uz^2)  */
    vunpckhpd %xmm7, %xmm7, %xmm12     /* ux^2                   */
    vextractf128 $1, %ymm7, %xmm13     /* (uy^2, uz^2)           */
    vunpckhpd %xmm13, %xmm13, %xmm14   /* uz^2                   */
    vaddsd  %xmm13, %xmm12, %xmm12     /* ux^2 + uy^2            */
    vaddsd  %xmm14, %xmm12, %xmm12     /* ... + uz^2             */
    vmulsd  %xmm15, %xmm12, %xmm12     /* k+ = 0.5 * sum         */

    /* ---- e+ = max(smalle, q+ - k+) ---- */
    vsubsd  %xmm12, %xmm1, %xmm1       /* q+ - k+                */
    vmaxsd  %xmm6, %xmm1, %xmm1        /* e+                     */
    vmovsd  %xmm1, 40(%rdx)            /* s[i].e                 */

    addq    $48, %rsi                  /* next s0 cell           */
    addq    $48, %rdx                  /* next s cell            */
    addq    $40, %rcx                  /* next face              */
    subq    $1, %rdi
    jne     .Lloop

.Ldone:
    vzeroupper
    ret
    .size   spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .p2align 3
.LChalf:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
