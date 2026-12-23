/*
 * spark_rkupdate
 *
 * void spark_rkupdate(long n, const double *s0, double *s,
 *                     const double *flux,
 *                     double dt, double dx,
 *                     double c1, double c2, double c3,
 *                     double smalldens, double smalle);
 *
 * Layout
 *   s0 , s : n cells x 6 doubles
 *            [0] density, [1] vx, [2] vy, [3] vz, [4] total energy / mass,
 *            [5] internal energy / mass
 *   flux   : (n+1) faces x 5 doubles
 *            [0] mass, [1] x-momentum, [2] y-momentum, [3] z-momentum,
 *            [4] energy
 *
 * For every cell i
 *   U0 = (rho0, rho0*vx0, rho0*vy0, rho0*vz0, rho0*q0)      (from s0)
 *   Us = (rhos, rhos*vxs, rhos*vys, rhos*vzs, rhos*qs)      (from s)
 *   DF = (flux[5(i+1)+w] - flux[5 i + w]) / dx
 *   U  = c1*U0 + c2*Us - theta*DF,   theta = c3*dt
 *   rho+ = max(rho~, smalldens)
 *   u+   = m~ / rho+
 *   q+   = max(smalle, E~/rho+)
 *   k+   = 0.5*|u+|^2
 *   e+   = max(smalle, q+ - k+)
 *   s[6i..6i+5] = (rho+, ux+, uy+, uz+, q+, e+)
 *
 * x86-64 System V ABI, SSE2/AVX/AVX2 only.  No calls, no stack use.
 */

        .text
        .p2align 4
        .globl  spark_rkupdate
        .type   spark_rkupdate, @function
spark_rkupdate:
        /* register arguments
           rdi : n
           rsi : s0  (moving pointer)
           rdx : s   (moving pointer)
           rcx : flux (moving pointer, points at face i = left face of cell i)
           xmm0: dt     xmm1: dx     xmm2: c1    xmm3: c2   xmm4: c3
           xmm5: smalldens            xmm6: smalle                             */

        testq   %rdi, %rdi
        jle     .Ldone

        vmulsd  %xmm0, %xmm4, %xmm7          /* xmm7 = theta = c3*dt           */
        vbroadcastsd %xmm2, %ymm8            /* ymm8  = c1    x 4              */
        vbroadcastsd %xmm3, %ymm9            /* ymm9  = c2    x 4              */
        vbroadcastsd %xmm7, %ymm10           /* ymm10 = theta x 4              */
        vbroadcastsd %xmm1, %ymm11           /* ymm11 = dx    x 4  (lane0=dx)  */
        movabs  $0x3FE0000000000000, %rax
        movq    %rax, %xmm12                 /* xmm12 = 0.5                    */

        .p2align 4
.Lloop:
        /* ---- U0 lanes 1..4 : rho0*(vx0,vy0,vz0,q0) ---- */
        vbroadcastsd (%rsi), %ymm3            /* ymm3  = rho0 x 4               */
        vmovupd  8(%rsi), %ymm4               /* (vx0,vy0,vz0,q0)               */
        vmulpd   %ymm3, %ymm4, %ymm4          /* U0[1..4]                       */

        /* ---- Us lanes 1..4 : rhos*(vxs,vys,vzs,qs) ---- */
        vbroadcastsd (%rdx), %ymm7            /* ymm7  = rhos x 4               */
        vmovupd  8(%rdx), %ymm13              /* (vxs,vys,vzs,qs)               */
        vmulpd   %ymm7, %ymm13, %ymm13        /* Us[1..4]                       */

        /* ---- DF[1..4] = (F+ - F-)/dx ---- */
        vmovupd  8(%rcx), %ymm0               /* Fm[1..4]  (left face)          */
        vmovupd  48(%rcx), %ymm1              /* Fp[1..4]  (right face)         */
        vsubpd   %ymm0, %ymm1, %ymm0          /* F+ - F-                        */
        vdivpd   %ymm11, %ymm0, %ymm0         /* / dx                           */

        /* ---- U[1..4] = c1*U0 + c2*Us - theta*DF ---- */
        vmulpd   %ymm8, %ymm4, %ymm4          /* c1*U0[1..4]                    */
        vmulpd   %ymm9, %ymm13, %ymm13        /* c2*Us[1..4]                    */
        vaddpd   %ymm13, %ymm4, %ymm4         /* c1*U0 + c2*Us                  */
        vmulpd   %ymm10, %ymm0, %ymm0         /* theta*DF[1..4]                 */
        vsubpd   %ymm0, %ymm4, %ymm4          /* (mx,my,mz,E)                   */

        /* ---- mass lane (scalar) ---- */
        vmovsd   (%rcx), %xmm0                /* Fm0                            */
        vmovsd   40(%rcx), %xmm1              /* Fp0                            */
        vsubsd   %xmm0, %xmm1, %xmm0          /* Fp0 - Fm0                      */
        vdivsd   %xmm11, %xmm0, %xmm0         /* df0                            */
        vmulsd   %xmm8, %xmm3, %xmm1          /* c1*rho0   (xmm3 lane0 = rho0)  */
        vmulsd   %xmm9, %xmm7, %xmm2          /* c2*rhos   (xmm7 lane0 = rhos)  */
        vaddsd   %xmm2, %xmm1, %xmm1          /* c1*rho0 + c2*rhos              */
        vmulsd   %xmm10, %xmm0, %xmm0         /* theta*df0                      */
        vsubsd   %xmm0, %xmm1, %xmm1          /* rho~                           */
        vmaxsd   %xmm5, %xmm1, %xmm1          /* rho+ = max(rho~, smalldens)    */

        /* ---- (ux,uy,uz,q_raw) = (mx,my,mz,E) / rho+ ---- */
        vbroadcastsd %xmm1, %ymm0             /* AVX2 : rho+ x 4                */
        vdivpd   %ymm0, %ymm4, %ymm4          /* (ux, uy, uz, q_raw)            */

        vmovupd  %xmm4, 8(%rdx)               /* s[1]=ux , s[2]=uy              */

        vextractf128 $1, %ymm4, %xmm2         /* (uz, q_raw)                    */
        vmovsd   %xmm2, 24(%rdx)              /* s[3]=uz                        */
        vunpckhpd %xmm2, %xmm2, %xmm3         /* (q_raw, q_raw)                 */
        vmaxsd   %xmm6, %xmm3, %xmm3          /* q+ = max(q_raw, smalle)        */

        /* ---- k = 0.5*(ux^2 + uy^2 + uz^2) ---- */
        vmulsd   %xmm4, %xmm4, %xmm0          /* ux^2                           */
        vunpckhpd %xmm4, %xmm4, %xmm7         /* (uy, uy)                       */
        vmulsd   %xmm7, %xmm7, %xmm7          /* uy^2                           */
        vmulsd   %xmm2, %xmm2, %xmm2          /* uz^2                           */
        vaddsd   %xmm7, %xmm0, %xmm0          /* ux^2 + uy^2                    */
        vaddsd   %xmm2, %xmm0, %xmm0          /* + uz^2                         */
        vmulsd   %xmm12, %xmm0, %xmm0         /* k = 0.5 * |u|^2                */

        /* ---- e+ = max(smalle, q+ - k) ---- */
        vsubsd   %xmm0, %xmm3, %xmm0          /* q+ - k                         */
        vmaxsd   %xmm6, %xmm0, %xmm0          /* e+                             */

        /* ---- store (rho+, ux, uy, uz, q+, e+) ---- */
        vmovsd   %xmm1, (%rdx)                /* s[0] = rho+                    */
        vunpcklpd %xmm0, %xmm3, %xmm0         /* (q+, e+)                       */
        vmovupd  %xmm0, 32(%rdx)              /* s[4]=q+ , s[5]=e+              */

        addq     $48, %rsi                    /* next cell of s0                */
        addq     $48, %rdx                    /* next cell of s                 */
        addq     $40, %rcx                    /* next face of flux              */
        decq     %rdi
        jne      .Lloop

.Ldone:
        ret
        .size   spark_rkupdate, .-spark_rkupdate

        .section .note.GNU-stack,"",@progbits
