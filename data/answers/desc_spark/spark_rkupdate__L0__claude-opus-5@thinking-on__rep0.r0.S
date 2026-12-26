/* spark_rkupdate: RK state update for 1-D hydro sweep
 *
 * void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
 *                     double dt, double dx, double c1, double c2, double c3,
 *                     double smalldens, double smalle)
 *
 *  rdi = n
 *  rsi = s0      (6 doubles / cell)
 *  rdx = s       (6 doubles / cell, in/out)
 *  rcx = flux    (5 doubles / face, n+1 faces)
 *  xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
 *  xmm5 = smalldens, xmm6 = smalle
 *
 * Uses AVX/AVX2 only (no FMA, so rounding matches the scalar C reference).
 */

        .text
        .globl  spark_rkupdate
        .type   spark_rkupdate, @function
spark_rkupdate:
        .cfi_startproc

        testq   %rdi, %rdi
        jle     .Ldone

/* ---- set up loop-invariant registers -------------------------------- *
 *  ymm0 = c1 (bcast)   ymm1 = c2 (bcast)   ymm2 = c3 (bcast)
 *  ymm3 = r = dt/dx    xmm4 = smalldens    xmm5 = smalle   xmm6 = 0.5
 * -------------------------------------------------------------------- */
        vdivsd       %xmm1, %xmm0, %xmm7      /* r = dt / dx            */
        vbroadcastsd %xmm2, %ymm0             /* c1                     */
        vbroadcastsd %xmm3, %ymm1             /* c2                     */
        vbroadcastsd %xmm4, %ymm2             /* c3                     */
        vbroadcastsd %xmm7, %ymm3             /* r                      */
        vmovapd      %xmm5, %xmm4             /* smalldens              */
        vmovapd      %xmm6, %xmm5             /* smalle                 */
        vmovsd       .Lhalf(%rip), %xmm6      /* 0.5                    */

        .p2align 4
.Lloop:
/* ---- u0[0..3] = { a0, a0*a1, a0*a2, a0*a3 },  u0[4] = a0*a4 -------- */
        vmovupd      (%rsi), %ymm7            /* [a0,a1,a2,a3]          */
        vbroadcastsd (%rsi), %ymm8            /* a0                     */
        vmulpd       %ymm7, %ymm8, %ymm9
        vblendpd     $1, %ymm7, %ymm9, %ymm9  /* lane0 <- a0 exactly    */
        vmulsd       32(%rsi), %xmm8, %xmm10  /* a0 * a[ENER]           */

/* ---- us[0..3], us[4] from current state b -------------------------- */
        vmovupd      (%rdx), %ymm7            /* [b0,b1,b2,b3]          */
        vbroadcastsd (%rdx), %ymm8            /* b0                     */
        vmulpd       %ymm7, %ymm8, %ymm11
        vblendpd     $1, %ymm7, %ymm11, %ymm11
        vmulsd       32(%rdx), %xmm8, %xmm12  /* b0 * b[ENER]           */

/* ---- flux differences fr - fl ------------------------------------- */
        vmovupd      40(%rcx), %ymm13
        vsubpd       (%rcx), %ymm13, %ymm13   /* d[0..3]                */
        vmovsd       72(%rcx), %xmm14
        vsubsd       32(%rcx), %xmm14, %xmm14 /* d[4]                   */

/* ---- u = c1*u0 + c2*us - c3*(r*d) --------------------------------- */
        vmulpd       %ymm0, %ymm9,  %ymm9
        vmulpd       %ymm1, %ymm11, %ymm11
        vaddpd       %ymm11, %ymm9, %ymm9
        vmulpd       %ymm3, %ymm13, %ymm13    /* r*d                    */
        vmulpd       %ymm2, %ymm13, %ymm13    /* c3*(r*d)               */
        vsubpd       %ymm13, %ymm9, %ymm9     /* u[0..3]                */

        vmulsd       %xmm0, %xmm10, %xmm10
        vmulsd       %xmm1, %xmm12, %xmm12
        vaddsd       %xmm12, %xmm10, %xmm10
        vmulsd       %xmm3, %xmm14, %xmm14
        vmulsd       %xmm2, %xmm14, %xmm14
        vsubsd       %xmm14, %xmm10, %xmm10   /* u[4]                   */

/* ---- rho = max(u[0], smalldens)  (NaN -> smalldens) --------------- */
        vmaxsd       %xmm4, %xmm9, %xmm15

/* pack u[4] into lane 0 so one vdivpd handles all four quotients */
        vblendpd     $1, %ymm10, %ymm9, %ymm9 /* [u4, u1, u2, u3]       */
        vbroadcastsd %xmm15, %ymm8            /* rho                    */
        vdivpd       %ymm8, %ymm9, %ymm9      /* [e_raw, vx, vy, vz]    */

/* ---- e = max(smalle, e_raw)  (NaN -> e_raw) ----------------------- */
        vmaxsd       %xmm9, %xmm5, %xmm10

/* ---- store density + velocities + energy -------------------------- */
        vblendpd     $1, %ymm15, %ymm9, %ymm7 /* [rho, vx, vy, vz]      */
        vmovupd      %ymm7, (%rdx)
        vmovsd       %xmm10, 32(%rdx)

/* ---- ei = e - 0.5*(vx*vx + vy*vy + vz*vz) ------------------------- */
        vmulpd       %ymm9, %ymm9, %ymm9      /* [*, vx^2, vy^2, vz^2]  */
        vextractf128 $1, %ymm9, %xmm11        /* [vy^2, vz^2]           */
        vunpckhpd    %xmm9, %xmm9, %xmm12     /* [vx^2, vx^2]           */
        vaddsd       %xmm11, %xmm12, %xmm12   /* vx^2 + vy^2            */
        vunpckhpd    %xmm11, %xmm11, %xmm13   /* [vz^2, vz^2]           */
        vaddsd       %xmm13, %xmm12, %xmm12   /* + vz^2                 */
        vmulsd       %xmm6, %xmm12, %xmm12    /* 0.5 * sum              */
        vsubsd       %xmm12, %xmm10, %xmm12   /* ei                     */
        vmaxsd       %xmm12, %xmm5, %xmm12    /* max(smalle, ei)        */
        vmovsd       %xmm12, 40(%rdx)

        addq         $48, %rsi
        addq         $48, %rdx
        addq         $40, %rcx
        decq         %rdi
        jnz          .Lloop

        vzeroupper
.Ldone:
        ret
        .cfi_endproc
        .size   spark_rkupdate, .-spark_rkupdate

        .section .rodata
        .align  8
.Lhalf:
        .quad   0x3fe0000000000000      /* 0.5 */

        .section .note.GNU-stack,"",@progbits
