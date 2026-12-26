        .text
        .globl  spark_rkupdate
        .type   spark_rkupdate, @function

/*
 * void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
 *                     double dt, double dx, double c1, double c2, double c3,
 *                     double smalldens, double smalle);
 *
 * SysV AMD64:
 *   rdi = n, rsi = s0, rdx = s, rcx = flux
 *   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
 *   xmm5 = smalldens, xmm6 = smalle
 *
 * 6 doubles / cell (DENS, VELX, VELY, VELZ, ENER, EINT), 5 doubles / face.
 * The state vectors used here are
 *   u0   = (a0, a0*a1, a0*a2, a0*a3, a0*a4)
 *   us   = (b0, b0*b1, b0*b2, b0*b3, b0*b4)
 *   diff = (fl - fr)                  ( = -(fr - fl), exactly in IEEE )
 *   u    = (c1*u0 + c2*us) + c3*(r*diff)
 */
spark_rkupdate:
        vdivsd          %xmm1, %xmm0, %xmm0     /* r = dt / dx              */
        vbroadcastsd    %xmm0, %ymm11           /* r  x 4  (xmm11 = r)      */
        vbroadcastsd    %xmm2, %ymm14           /* c1 x 4  (xmm14 = c1)     */
        vbroadcastsd    %xmm3, %ymm13           /* c2 x 4  (xmm13 = c2)     */
        vbroadcastsd    %xmm4, %ymm12           /* c3 x 4  (xmm12 = c3)     */
        vmovapd         %xmm5, %xmm15           /* smalldens                */
        vmovapd         %xmm6, %xmm10           /* smalle                   */

        testq           %rdi, %rdi
        jle             .Ldone

.Lloop:
        /* ---- u0[1..4] = a0 * (a1..a4) ---- */
        vbroadcastsd    0(%rsi), %ymm0          /* ymm0 = a0 x 4            */
        vmovupd         8(%rsi), %ymm1          /* ymm1 = a1..a4            */
        vmulpd          %ymm0, %ymm1, %ymm1     /* ymm1 = u0[1..4]          */

        /* ---- us[1..4] = b0 * (b1..b4) ---- */
        vbroadcastsd    0(%rdx), %ymm2          /* ymm2 = b0 x 4            */
        vmovupd         8(%rdx), %ymm3          /* ymm3 = b1..b4            */
        vmulpd          %ymm2, %ymm3, %ymm3     /* ymm3 = us[1..4]          */

        /* ---- diff[1..4] = fl[1..4] - fr[1..4] ---- */
        vmovupd         48(%rcx), %ymm4         /* fr[1..4]                 */
        vmovupd          8(%rcx), %ymm5         /* fl[1..4]                 */
        vsubpd          %ymm4, %ymm5, %ymm5     /* fl - fr  (=-(fr-fl))     */

        /* ---- u[1..4] = (c1*u0 + c2*us) + c3*(r*diff) ---- */
        vmulpd          %ymm14, %ymm1, %ymm6    /* c1 * u0                  */
        vmulpd          %ymm13, %ymm3, %ymm7    /* c2 * us                  */
        vaddpd          %ymm7, %ymm6, %ymm6     /* c1*u0 + c2*us            */
        vmulpd          %ymm11, %ymm5, %ymm5    /* r * diff                 */
        vmulpd          %ymm12, %ymm5, %ymm5    /* c3 * (r*diff)            */
        vaddpd          %ymm5, %ymm6, %ymm5     /* u[1..4] (vw,ve = YMM5)   */

        /* ---- u[0] (mass) ---- */
        vmulsd          %xmm14, %xmm0, %xmm0    /* c1 * a0                  */
        vmulsd          %xmm13, %xmm2, %xmm2    /* c2 * b0                  */
        vaddsd          %xmm2, %xmm0, %xmm0     /* c1*a0 + c2*b0            */
        vmovsd          40(%rcx), %xmm1         /* fr[0]                    */
        vmovsd           0(%rcx), %xmm2         /* fl[0]                    */
        vsubsd          %xmm1, %xmm2, %xmm2     /* fl[0] - fr[0]            */
        vmulsd          %xmm11, %xmm2, %xmm2    /* r * diff                 */
        vmulsd          %xmm12, %xmm2, %xmm2    /* c3 * (r*diff)            */
        vaddsd          %xmm2, %xmm0, %xmm0     /* u[0]                     */

        /* ---- rho = (u[0] > smalldens) ? u[0] : smalldens ---- */
        vmaxsd          %xmm15, %xmm0, %xmm9

        /* ---- (vx, vy, vz, e) = u[1..4] / rho ---- */
        vbroadcastsd    %xmm9, %ymm8            /* rho x 4                  */
        vdivpd          %ymm8, %ymm5, %ymm5     /* vx, vy, vz, e            */

        /* ---- b[VELX..ENER] (ENER is fixed up just below) ---- */
        vmovupd         %ymm5, 8(%rdx)

        /* ---- e = (smalle > e) ? smalle : e ---- */
        vextractf128    $1, %ymm5, %xmm0        /* [vz, e]                  */
        vunpckhpd       %xmm0, %xmm0, %xmm1     /* [e,  e]                  */
        vmaxsd          %xmm1, %xmm10, %xmm0    /* clamped e                */
        vmovsd          %xmm0, 32(%rdx)         /* b[ENER]                  */

        /* ---- eint = (smalle > ei) ? smalle : ei ----
             ei = e - 0.5*(vx*vx + vy*vy + vz*vz)  evaluated in that order   */
        vmulpd          %ymm5, %ymm5, %ymm6     /* vx^2, vy^2, vz^2, e^2    */
        vhaddpd         %xmm6, %xmm6, %xmm1     /* vx^2 + vy^2              */
        vextractf128    $1, %ymm6, %xmm2        /* [vz^2, e^2]              */
        vaddsd          %xmm2, %xmm1, %xmm1     /* ... + vz^2               */
        vmulsd          .Lhalf(%rip), %xmm1, %xmm1      /* 0.5 * (...)      */
        vsubsd          %xmm1, %xmm0, %xmm2     /* ei = e - t               */
        vmaxsd          %xmm2, %xmm10, %xmm1    /* (smalle > ei) ? ...      */
        vmovsd          %xmm1, 40(%rdx)         /* b[EINT]                  */

        /* ---- b[DENS] = rho ---- */
        vmovsd          %xmm9, 0(%rdx)

        addq            $48, %rsi               /* next s0 cell (6 dbl)     */
        addq            $48, %rdx               /* next s   cell            */
        addq            $40, %rcx               /* next face   (5 dbl)      */
        decq            %rdi
        jnz             .Lloop

.Ldone:
        vzeroupper
        ret

        .size   spark_rkupdate, .-spark_rkupdate

        .section .rodata
        .align 8
.Lhalf:
        .double 0.5
