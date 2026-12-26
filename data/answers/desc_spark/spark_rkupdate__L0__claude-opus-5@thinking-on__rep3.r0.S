/* spark_rkupdate: RK state update for 1D sweep, x86-64 AVX2, System V ABI
 *
 * void spark_rkupdate(long n,              %rdi
 *                     const double *s0,    %rsi
 *                     double *s,           %rdx
 *                     const double *flux,  %rcx
 *                     double dt,           %xmm0
 *                     double dx,           %xmm1
 *                     double c1,           %xmm2
 *                     double c2,           %xmm3
 *                     double c3,           %xmm4
 *                     double smalldens,    %xmm5
 *                     double smalle)       %xmm6
 *
 * Layout: 6 doubles per cell (DENS,VELX,VELY,VELZ,ENER,EINT),
 *         5 doubles per face (mass, momx, momy, momz, ener).
 *
 * Components 1..4 of the conserved vector are handled with one ymm
 * register (they are contiguous in both s/s0 at offset +8 and in the
 * flux array at offset +8); component 0 (density) is handled scalar.
 */

        .section .rodata
        .align 8
.LC_half:
        .double 0.5

        .text
        .globl  spark_rkupdate
        .type   spark_rkupdate, @function
spark_rkupdate:
        testq           %rdi, %rdi              /* n >= 1 per contract, but be safe */
        jle             .Ldone

        vdivsd          %xmm1, %xmm0, %xmm0     /* r = dt / dx                      */
        vbroadcastsd    %xmm0, %ymm13           /* ymm13 = r                        */
        vbroadcastsd    %xmm2, %ymm10           /* ymm10 = c1                       */
        vbroadcastsd    %xmm3, %ymm11           /* ymm11 = c2                       */
        vbroadcastsd    %xmm4, %ymm12           /* ymm12 = c3                       */
        vbroadcastsd    %xmm6, %ymm14           /* ymm14 = smalle                   */
        vmovapd         %xmm5, %xmm15           /* xmm15 = smalldens (scalar)       */
        vmovsd          .LC_half(%rip), %xmm9   /* xmm9  = 0.5                      */

        .align 16
.Lloop:
        /* ---- loads: old state, current state ------------------------------ */
        vmovsd          (%rsi), %xmm0           /* a[DENS]                          */
        vmovsd          (%rdx), %xmm1           /* b[DENS]                          */
        vmovupd         8(%rsi), %ymm2          /* a[VELX..ENER]                    */
        vmovupd         8(%rdx), %ymm3          /* b[VELX..ENER]                    */
        vbroadcastsd    (%rsi), %ymm4           /* a[DENS] splat                    */
        vbroadcastsd    (%rdx), %ymm5           /* b[DENS] splat                    */

        /* ---- u0[1..4] = rho0*v0,  us[1..4] = rhos*vs ---------------------- */
        vmulpd          %ymm4, %ymm2, %ymm2     /* u0[1..4]                         */
        vmulpd          %ymm5, %ymm3, %ymm3     /* us[1..4]                         */
        vmulpd          %ymm10, %ymm2, %ymm2    /* c1*u0                            */
        vmulpd          %ymm11, %ymm3, %ymm3    /* c2*us                            */
        vaddpd          %ymm3, %ymm2, %ymm2     /* c1*u0 + c2*us                    */

        /* ---- flux divergence for components 1..4 -------------------------- */
        vmovupd         48(%rcx), %ymm6         /* fr[1..4]  (face i+1, +40 +8)     */
        vsubpd          8(%rcx), %ymm6, %ymm6   /* fr - fl                          */
        vmulpd          %ymm13, %ymm6, %ymm6    /* r*(fr-fl)                        */
        vmulpd          %ymm12, %ymm6, %ymm6    /* c3*(r*(fr-fl))                   */
        vsubpd          %ymm6, %ymm2, %ymm2     /* u[1..4]                          */

        /* ---- density component (scalar) ----------------------------------- */
        vmulsd          %xmm10, %xmm0, %xmm0    /* c1*u0[0]                         */
        vmulsd          %xmm11, %xmm1, %xmm1    /* c2*us[0]                         */
        vaddsd          %xmm1, %xmm0, %xmm0
        vmovsd          40(%rcx), %xmm7         /* fr[0]                            */
        vsubsd          (%rcx), %xmm7, %xmm7    /* fr[0]-fl[0]                      */
        vmulsd          %xmm13, %xmm7, %xmm7    /* r*(...)                          */
        vmulsd          %xmm12, %xmm7, %xmm7    /* c3*(r*(...))                     */
        vsubsd          %xmm7, %xmm0, %xmm0     /* u[0]                             */
        vmaxsd          %xmm15, %xmm0, %xmm0    /* rho = u[0]>smalldens? u[0]:sd    */

        /* ---- primitives: divide by rho ------------------------------------ */
        vbroadcastsd    %xmm0, %ymm8
        vdivpd          %ymm8, %ymm2, %ymm2     /* [vx, vy, vz, e]                  */

        /* clamp only the energy lane: e = smalle>e ? smalle : e              */
        vmaxpd          %ymm2, %ymm14, %ymm3
        vblendpd        $8, %ymm3, %ymm2, %ymm2

        /* ---- store rho, vx, vy, vz, e ------------------------------------- */
        vmovupd         %ymm2, 8(%rdx)
        vmovsd          %xmm0, (%rdx)

        /* ---- internal energy: ei = e - 0.5*(vx^2+vy^2+vz^2) --------------- */
        vextractf128    $1, %ymm2, %xmm4        /* [vz, e]                          */
        vmulpd          %xmm2, %xmm2, %xmm5     /* [vx*vx, vy*vy]                   */
        vhaddpd         %xmm5, %xmm5, %xmm5     /* vx*vx + vy*vy                    */
        vmulsd          %xmm4, %xmm4, %xmm6     /* vz*vz                            */
        vaddsd          %xmm6, %xmm5, %xmm5     /* (vx^2+vy^2) + vz^2               */
        vmulsd          %xmm9, %xmm5, %xmm5     /* 0.5*(...)                        */
        vunpckhpd       %xmm4, %xmm4, %xmm6     /* e                                */
        vsubsd          %xmm5, %xmm6, %xmm6     /* ei                               */
        vmaxsd          %xmm6, %xmm14, %xmm6    /* smalle>ei ? smalle : ei          */
        vmovsd          %xmm6, 40(%rdx)

        /* ---- advance ------------------------------------------------------ */
        addq            $48, %rsi               /* 6 doubles                        */
        addq            $48, %rdx
        addq            $40, %rcx               /* 5 doubles                        */
        decq            %rdi
        jne             .Lloop

        vzeroupper
.Ldone:
        ret
        .size   spark_rkupdate, .-spark_rkupdate
        .section .note.GNU-stack,"",@progbits
