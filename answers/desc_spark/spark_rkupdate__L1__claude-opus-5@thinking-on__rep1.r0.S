/* spark_rkupdate: Runge-Kutta style conservative update
 *
 * void spark_rkupdate(long n, const double *s0, double *s,
 *                     const double *flux, double dt, double dx,
 *                     double c1, double c2, double c3,
 *                     double smalldens, double smalle)
 *
 * Integer args:  rdi = n, rsi = s0, rdx = s, rcx = flux
 * Double args:   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2,
 *                xmm4 = c3, xmm5 = smalldens, xmm6 = smalle
 *
 * Layout: 6 doubles per cell in s0/s (rho,vx,vy,vz,E,e)
 *         5 doubles per face in flux (mass,mx,my,mz,energy)
 *
 * Components 0..3 (rho, rho*vx, rho*vy, rho*vz) are handled with
 * 256-bit packed arithmetic, component 4 (rho*E) with scalar ops.
 * No FMA is used, so each multiply/add rounds exactly as written.
 */

        .section .rodata
        .align 32
.LC_signmask:
        .quad   0x8000000000000000
        .quad   0x0000000000000000
.LC_half:
        .double 0.5

        .text
        .globl  spark_rkupdate
        .type   spark_rkupdate, @function
spark_rkupdate:
        testq   %rdi, %rdi
        jle     .Ldone

        /* ---- precompute constants ---- */
        vdivsd  %xmm1, %xmm0, %xmm7            /* xmm7 = dt/dx            */
        vxorpd  .LC_signmask(%rip), %xmm7, %xmm7 /* xmm7 = -(dt/dx)       */

        vbroadcastsd %xmm7, %ymm11             /* ymm11 = -(dt/dx)        */
        vbroadcastsd %xmm2, %ymm8              /* ymm8  = c1              */
        vbroadcastsd %xmm3, %ymm9              /* ymm9  = c2              */
        vbroadcastsd %xmm4, %ymm10             /* ymm10 = c3              */
        vmovapd %xmm5, %xmm12                  /* xmm12 = smalldens       */
        vmovapd %xmm6, %xmm13                  /* xmm13 = smalle          */
        vmovsd  .LC_half(%rip), %xmm14         /* xmm14 = 0.5             */

        .align 16
.Lloop:
        /* ---- U0 = (rho0, rho0*vx0, rho0*vy0, rho0*vz0, rho0*E0) ---- */
        vbroadcastsd (%rsi), %ymm0              /* rho0                   */
        vmulpd  (%rsi), %ymm0, %ymm1            /* (rho0^2,r*vx,r*vy,r*vz)*/
        vblendpd $1, %ymm0, %ymm1, %ymm1        /* lane0 <- rho0          */
        vmulsd  32(%rsi), %xmm0, %xmm2          /* rho0*E0                */

        /* ---- Us = (rho, rho*vx, rho*vy, rho*vz, rho*E) ---- */
        vbroadcastsd (%rdx), %ymm0              /* rho                    */
        vmulpd  (%rdx), %ymm0, %ymm3
        vblendpd $1, %ymm0, %ymm3, %ymm3        /* lane0 <- rho           */
        vmulsd  32(%rdx), %xmm0, %xmm4          /* rho*E                  */

        /* ---- flux difference: flux[i+1][k] - flux[i][k] ---- */
        vmovupd 40(%rcx), %ymm5
        vsubpd  (%rcx), %ymm5, %ymm5            /* components 0..3        */
        vmovsd  72(%rcx), %xmm6
        vsubsd  32(%rcx), %xmm6, %xmm6          /* component 4            */

        /* ---- W = (c1*U0 + c2*Us) + c3*((-(dt/dx))*dflux) ---- */
        vmulpd  %ymm8, %ymm1, %ymm1
        vmulpd  %ymm9, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        vmulpd  %ymm11, %ymm5, %ymm5
        vmulpd  %ymm10, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1             /* W[0..3]                */

        vmulsd  %xmm8, %xmm2, %xmm2
        vmulsd  %xmm9, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2
        vmulsd  %xmm11, %xmm6, %xmm6
        vmulsd  %xmm10, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm2, %xmm2             /* W[4]                   */

        /* ---- rho' = max(W[0], smalldens) ---- */
        vmaxsd  %xmm12, %xmm1, %xmm7            /* xmm7 = rho'            */
        vbroadcastsd %xmm7, %ymm0

        /* ---- velocities and store (rho', vx', vy', vz') ---- */
        vdivpd  %ymm0, %ymm1, %ymm1             /* W[k]/rho'              */
        vblendpd $1, %ymm0, %ymm1, %ymm1        /* lane0 <- rho'          */
        vmovupd %ymm1, (%rdx)

        /* ---- E' = max(W[4]/rho', smalle) ---- */
        vdivsd  %xmm7, %xmm2, %xmm2
        vmaxsd  %xmm13, %xmm2, %xmm2            /* xmm2 = E'              */
        vmovsd  %xmm2, 32(%rdx)

        /* ---- e' = max(E' - 0.5*(vx'^2+vy'^2+vz'^2), smalle) ---- */
        vunpckhpd %xmm1, %xmm1, %xmm3           /* vx'                    */
        vextractf128 $1, %ymm1, %xmm4           /* (vy', vz')             */
        vmulsd  %xmm3, %xmm3, %xmm3             /* vx'^2                  */
        vunpckhpd %xmm4, %xmm4, %xmm5           /* vz'                    */
        vmulsd  %xmm4, %xmm4, %xmm4             /* vy'^2                  */
        vaddsd  %xmm4, %xmm3, %xmm3
        vmulsd  %xmm5, %xmm5, %xmm5             /* vz'^2                  */
        vaddsd  %xmm5, %xmm3, %xmm3
        vmulsd  %xmm14, %xmm3, %xmm3            /* 0.5*(...)              */
        vsubsd  %xmm3, %xmm2, %xmm3             /* E' - 0.5*(...)         */
        vmaxsd  %xmm13, %xmm3, %xmm3
        vmovsd  %xmm3, 40(%rdx)

        /* ---- advance ---- */
        addq    $48, %rsi
        addq    $48, %rdx
        addq    $40, %rcx
        decq    %rdi
        jnz     .Lloop

        vzeroupper
.Ldone:
        ret
        .size   spark_rkupdate, .-spark_rkupdate
        .section .note.GNU-stack,"",@progbits
