/* spark_rkupdate: RK stage update for 1-D hydro state with 6 components/cell
 *
 *  void spark_rkupdate(long n, const double *s0, double *s,
 *                      const double *flux, double dt, double dx,
 *                      double c1, double c2, double c3,
 *                      double smalldens, double smalle)
 *
 *  System V AMD64:
 *    rdi = n, rsi = s0, rdx = s, rcx = flux
 *    xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
 *    xmm5 = smalldens, xmm6 = smalle
 *
 *  call-id: 751471
 */

    .section .rodata
    .align 16
.LCsign:
    .quad   0x8000000000000000
    .quad   0x8000000000000000
.LCone:
    .double 1.0
.LChalf:
    .double 0.5

    .text
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function
spark_rkupdate:
    testq   %rdi, %rdi
    jle     .Lret

    /* nd = -(dt/dx) */
    vdivsd  %xmm1, %xmm0, %xmm0
    vxorpd  .LCsign(%rip), %xmm0, %xmm0

    /* broadcast the loop-invariant scalars (low lane keeps the scalar too) */
    vbroadcastsd %xmm0, %ymm1            /* nd        */
    vbroadcastsd %xmm2, %ymm2            /* c1        */
    vbroadcastsd %xmm3, %ymm3            /* c2        */
    vbroadcastsd %xmm4, %ymm4            /* c3        */
    vbroadcastsd .LCone(%rip), %ymm7     /* 1.0       */
    /* xmm5 = smalldens, xmm6 = smalle stay where they are */

    .align 16
.Lloop:
    /* ---- flux contribution for components 0..3 ------------------------ */
    vmovupd 40(%rcx), %ymm10             /* flux[i+1][0..3] */
    vsubpd  (%rcx), %ymm10, %ymm10       /* diff            */
    vmulpd  %ymm1, %ymm10, %ymm10        /* nd*diff         */
    vmulpd  %ymm4, %ymm10, %ymm10        /* c3*(nd*diff)    */

    /* ---- U0[0..3] = (rho0, rho0*vx0, rho0*vy0, rho0*vz0) -------------- */
    vmovupd (%rsi), %ymm8                /* rho0, vx0, vy0, vz0 */
    vbroadcastsd (%rsi), %ymm14          /* rho0 */
    vblendpd $1, %ymm7, %ymm8, %ymm8     /* 1.0,  vx0, vy0, vz0 */
    vmulpd  %ymm14, %ymm8, %ymm8

    /* ---- Us[0..3] = (rho, rho*vx, rho*vy, rho*vz) --------------------- */
    vmovupd (%rdx), %ymm9                /* rho, vx, vy, vz */
    vbroadcastsd (%rdx), %ymm15          /* rho */
    vblendpd $1, %ymm7, %ymm9, %ymm9     /* 1.0, vx, vy, vz */
    vmulpd  %ymm15, %ymm9, %ymm9

    /* ---- W[0..3] = c1*U0 + c2*Us + fluxterm --------------------------- */
    vmulpd  %ymm2, %ymm8, %ymm11
    vmulpd  %ymm3, %ymm9, %ymm12
    vaddpd  %ymm12, %ymm11, %ymm11
    vaddpd  %ymm10, %ymm11, %ymm11

    /* ---- rho' and velocities ----------------------------------------- */
    vmaxsd  %xmm5, %xmm11, %xmm0         /* rho' = max(W0, smalldens) */
    vbroadcastsd %xmm0, %ymm13
    vdivpd  %ymm13, %ymm11, %ymm11       /* lanes 1..3 = vx',vy',vz'  */
    vblendpd $1, %ymm13, %ymm11, %ymm12  /* rho', vx', vy', vz'       */
    vmovupd %ymm12, (%rdx)               /* store s[0..3]             */

    /* ---- energy component (k = 4) ------------------------------------ */
    vmovsd  72(%rcx), %xmm8              /* flux[i+1][4] */
    vsubsd  32(%rcx), %xmm8, %xmm8       /* diff         */
    vmulsd  %xmm1, %xmm8, %xmm8          /* nd*diff      */
    vmulsd  %xmm4, %xmm8, %xmm8          /* c3*(nd*diff) */

    vmulsd  32(%rsi), %xmm14, %xmm9      /* rho0*E0      */
    vmulsd  %xmm2, %xmm9, %xmm9          /* c1*U0[4]     */
    vmulsd  32(%rdx), %xmm15, %xmm10     /* rho*E        */
    vmulsd  %xmm3, %xmm10, %xmm10        /* c2*Us[4]     */
    vaddsd  %xmm10, %xmm9, %xmm9
    vaddsd  %xmm8, %xmm9, %xmm9          /* W4           */

    vdivsd  %xmm0, %xmm9, %xmm9          /* W4/rho'      */
    vmaxsd  %xmm6, %xmm9, %xmm9          /* E'           */
    vmovsd  %xmm9, 32(%rdx)

    /* ---- internal energy --------------------------------------------- */
    vmulpd  %ymm11, %ymm11, %ymm12       /* [-, vx'^2, vy'^2, vz'^2] */
    vextractf128 $1, %ymm12, %xmm13      /* [vy'^2, vz'^2]           */
    vunpckhpd %xmm12, %xmm12, %xmm8      /* vx'^2                    */
    vaddsd  %xmm13, %xmm8, %xmm8         /* vx'^2 + vy'^2            */
    vunpckhpd %xmm13, %xmm13, %xmm10     /* vz'^2                    */
    vaddsd  %xmm10, %xmm8, %xmm8         /* + vz'^2                  */
    vmulsd  .LChalf(%rip), %xmm8, %xmm8  /* 0.5*v^2                  */
    vsubsd  %xmm8, %xmm9, %xmm8          /* E' - 0.5*v^2             */
    vmaxsd  %xmm6, %xmm8, %xmm8          /* e'                       */
    vmovsd  %xmm8, 40(%rdx)

    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jne     .Lloop

    vzeroupper
.Lret:
    ret
    .size   spark_rkupdate, .-spark_rkupdate
    .section .note.GNU-stack,"",@progbits
