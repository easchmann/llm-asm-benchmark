        .text
        .globl  spark_rkupdate
        .type   spark_rkupdate, @function

/*
 * void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
 *                     double dt, double dx, double c1, double c2, double c3,
 *                     double smalldens, double smalle);
 *
 * System V AMD64 ABI arguments:
 *   rdi = n, rsi = s0, rdx = s, rcx = flux
 *   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
 *   xmm5 = smalldens, xmm6 = smalle
 *
 * Each cell holds 6 doubles: density, vx, vy, vz, e_total, e_int.
 * Faces hold 5 doubles: mass, x-mom, y-mom, z-mom, energy.
 *
 * Cell update (v = mass, momenta, energy):
 *   U_v = c1*U_v(s0) + c2*U_v(s) - c3*dt/dx*(flux_right - flux_left)
 *   rho   = max(U_mass, smalldens)
 *   vel   = (U_px, U_py, U_pz)/rho
 *   e     = max(U_energy/rho, smalle)
 *   e_int = max(e - 0.5*(vx^2+vy^2+vz^2), smalle)
 */

spark_rkupdate:
        /*
         * Stack frame (72 bytes, keeps rsp 16 byte aligned):
         *   0  -> k = c3*dt/dx      8  -> c1
         *  16  -> c2               24  -> smalldens
         *  32  -> smalle           40  -> 0.5
         *  48  -> scratch (broadcast source)
         *
         * Persistent broadcasts: ymm4 = k, ymm5 = c1, ymm6 = c2
         */
        subq    $72, %rsp

        vdivsd  %xmm1, %xmm0, %xmm0          /* dt/dx        */
        vmulsd  %xmm4, %xmm0, %xmm0          /* c3 * dt/dx   */
        vmovsd  %xmm0,   0(%rsp)             /* k            */
        vmovsd  %xmm2,   8(%rsp)             /* c1           */
        vmovsd  %xmm3,  16(%rsp)             /* c2           */
        vmovsd  %xmm5,  24(%rsp)             /* smalldens    */
        vmovsd  %xmm6,  32(%rsp)             /* smalle       */
        movabsq $0x3FE0000000000000, %rax    /* 0.5          */
        movq    %rax, 40(%rsp)

        vbroadcastsd   0(%rsp), %ymm4        /* k  broadcast */
        vbroadcastsd   8(%rsp), %ymm5        /* c1 broadcast */
        vbroadcastsd  16(%rsp), %ymm6        /* c2 broadcast */

        testq   %rdi, %rdi
        jle     .Ldone

        .p2align 4
.Lloop:
        /* ---------- load cell of s0 : (d0, vx0, vy0, vz0), e0 ---------- */
        vmovupd    (%rsi), %ymm0
        vmovsd   32(%rsi), %xmm2

        /* ---------- load cell of s : (d, vx, vy, vz), e ---------- */
        vmovupd    (%rdx), %ymm1
        vmovsd   32(%rdx), %xmm3

        /* ---------- load the two faces -------------------------- */
        vmovupd    (%rcx), %ymm7             /* face i   (m, px, py, pz) */
        vmovupd   40(%rcx), %ymm8            /* face i+1 (m, px, py, pz) */
        vmovsd   32(%rcx), %xmm11            /* face i   energy          */
        vmovsd   72(%rcx), %xmm12            /* face i+1 energy          */

        /* ---------- conserved momenta (lanes 1..3) -------------- */
        vbroadcastsd   (%rsi), %ymm13        /* d0 */
        vbroadcastsd   (%rdx), %ymm14        /* d  */
        vmulpd   %ymm13, %ymm0, %ymm0        /* (d0^2, d0*vx0, d0*vy0, d0*vz0) */
        vmulpd   %ymm14, %ymm1, %ymm1        /* (d^2 , d*vx , d*vy , d*vz )   */
        vmulpd    %ymm5, %ymm0, %ymm0        /* * c1 */
        vmulpd    %ymm6, %ymm1, %ymm1        /* * c2 */
        vaddpd     %ymm1, %ymm0, %ymm15      /* c1*(d0*vel0) + c2*(d*vel)  */
        vsubpd     %ymm7, %ymm8, %ymm7       /* fR - fL (m, px, py, pz)    */
        vmulpd     %ymm4, %ymm7, %ymm7       /* * k                        */
        vsubpd     %ymm7, %ymm15, %ymm15     /* conserved momenta          */

        /* ---------- conserved energy (scalar) ------------------- */
        vmovsd     (%rsi), %xmm9             /* d0 */
        vmulsd    8(%rsp), %xmm9, %xmm9      /* c1*d0 */
        vmovsd     (%rdx), %xmm10            /* d */
        vmulsd   16(%rsp), %xmm10, %xmm10    /* c2*d */
        vmulsd     %xmm2, %xmm9, %xmm13      /* c1*d0*e0 */
        vmulsd     %xmm3, %xmm10, %xmm14     /* c2*d*e   */
        vaddsd    %xmm14, %xmm13, %xmm13
        vsubsd    %xmm11, %xmm12, %xmm2      /* fR_energy - fL_energy */
        vmulsd     0(%rsp), %xmm2, %xmm2     /* * k */
        vsubsd     %xmm2, %xmm13, %xmm13     /* U4  */

        /* ---------- conserved mass (scalar) + density clamp ----- */
        vaddsd    %xmm10, %xmm9, %xmm9       /* c1*d0 + c2*d */
        vmovsd   40(%rcx), %xmm14            /* fR_mass */
        vsubsd     (%rcx), %xmm14, %xmm14    /* fR_mass - fL_mass */
        vmulsd     0(%rsp), %xmm14, %xmm14   /* * k */
        vsubsd    %xmm14, %xmm9, %xmm9       /* U0 */
        vmaxsd   24(%rsp), %xmm9, %xmm9      /* rho = max(U0, smalldens) */

        /* ---------- specific total energy ----------------------- */
        vdivsd     %xmm9, %xmm13, %xmm13     /* U4 / rho */
        vmaxsd   32(%rsp), %xmm13, %xmm13    /* e = max(e, smalle) */

        /* ---------- velocities ---------------------------------- */
        vmovsd     %xmm9, 48(%rsp)
        vbroadcastsd 48(%rsp), %ymm14        /* (rho, rho, rho, rho) */
        vdivpd    %ymm14, %ymm15, %ymm15     /* (garbage, vx, vy, vz) */

        /* ---------- |v|^2 -------------------------------------- */
        vxorpd    %ymm8, %ymm8, %ymm8
        vblendpd    $1, %ymm8, %ymm15, %ymm15  /* zero garbage lane */
        vmulpd    %ymm15, %ymm15, %ymm14       /* squares: (0, vx^2, vy^2, vz^2) */
        vextractf128 $1, %ymm14, %xmm10        /* (vy^2, vz^2) */
        vaddpd    %xmm10, %xmm14, %xmm14       /* (vy^2, vx^2+vz^2) */
        vhaddpd   %xmm14, %xmm14, %xmm14       /* sum = vx^2+vy^2+vz^2 */
        vmulsd    40(%rsp), %xmm14, %xmm14     /* 0.5*|v|^2 */
        vsubsd    %xmm14, %xmm13, %xmm10       /* e - 0.5*|v|^2 */
        vmaxsd   32(%rsp), %xmm10, %xmm10      /* e_int = max(..., smalle) */

        /* ---------- store the updated cell ---------------------- */
        vblendpd    $1, %ymm9, %ymm15, %ymm15  /* (rho, vx, vy, vz) */
        vmovupd    %ymm15, (%rdx)              /* density and velocities */
        vmovsd     %xmm13, 32(%rdx)            /* total energy per mass  */
        vmovsd     %xmm10, 40(%rdx)            /* internal energy/mass   */

        /* ---------- next cell ----------------------------------- */
        addq     $48, %rsi
        addq     $48, %rdx
        addq     $40, %rcx
        decq     %rdi
        jnz      .Lloop

.Ldone:
        addq     $72, %rsp
        ret

        .size   spark_rkupdate, .-spark_rkupdate

        .section .note.GNU-stack,"",@progbits
