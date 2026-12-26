/*
 * void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
 *                     double dt, double dx, double c1, double c2, double c3,
 *                     double smalldens, double smalle)
 *
 * SysV x86-64:
 *   rdi = n, rsi = s0, rdx = s, rcx = flux
 *   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
 *   xmm5 = smalldens, xmm6 = smalle
 *
 * State per cell: 6 doubles:
 *   0: density, 1..3: velocities, 4: total energy/mass, 5: internal energy/mass
 * Flux per face: 5 doubles:
 *   0: mass, 1..3: x/y/z momentum, 4: energy
 */

        .text
        .globl  spark_rkupdate
        .type   spark_rkupdate, @function
        .align  16
spark_rkupdate:
        /* k = c3 * (dt / dx); after this xmm0 holds k (scalar and broadcast) */
        vdivsd  %xmm1, %xmm0, %xmm0         /* dt/dx */
        vmulsd  %xmm4, %xmm0, %xmm0         /* k = c3 * dt/dx */
        vbroadcastsd %xmm0, %ymm0           /* k in all lanes (low lane preserved) */

        vmovsd  .Lhalf(%rip), %xmm1         /* 0.5 */
        vbroadcastsd %xmm2, %ymm2           /* c1 in all lanes */
        vbroadcastsd %xmm3, %ymm3           /* c2 in all lanes */

        mov     %rdi, %r10                  /* loop counter = n */

.Lloop:
        /*
         * ---- density component ----
         * val0 = c1*rho0 + c2*rho1 - k*(fr[0] - fl[0]); rho_new = max(val0, smalldens)
         */
        vmovsd  (%rsi), %xmm8               /* rho0 = s0[6i+0] */
        vmovsd  (%rdx), %xmm9               /* rho1 = s[6i+0]  */
        vbroadcastsd %xmm8, %ymm4           /* rho0 broadcast */
        vbroadcastsd %xmm9, %ymm7           /* rho1 broadcast */
        vmulsd  %xmm8, %xmm2, %xmm15        /* c1*rho0 */
        vmulsd  %xmm9, %xmm3, %xmm12        /* c2*rho1 */
        vaddsd  %xmm12, %xmm15, %xmm15      /* c1*rho0 + c2*rho1 */
        vmovsd  40(%rcx), %xmm12            /* mass flux, right face i+1 */
        vsubsd  (%rcx), %xmm12, %xmm12      /* right - left */
        vmulsd  %xmm0, %xmm12, %xmm12       /* k * (right - left) */
        vsubsd  %xmm12, %xmm15, %xmm15      /* combined mass */
        vmaxsd  %xmm5, %xmm15, %xmm9        /* new density >= smalldens */

        /*
         * ---- momentum (x,y,z) and energy components ----
         * U0 = rho0 * s0[1..4], U1 = rho1 * s[1..4]
         * val = c1*U0 + c2*U1 - k*(fr[1..4] - fl[1..4])
         * val[j] / rho_new, j = 0..3
         */
        vmovupd 8(%rsi), %ymm10             /* s0[1..4] = (vx,vy,vz,e) */
        vmulpd  %ymm4, %ymm10, %ymm10       /* rho0 * (...)  (conserved, s0) */
        vmovupd 8(%rdx), %ymm11             /* s[1..4] = (vx,vy,vz,e) */
        vmulpd  %ymm7, %ymm11, %ymm11       /* rho1 * (...)  (conserved, s) */
        vmulpd  %ymm2, %ymm10, %ymm13       /* c1*U0 */
        vmulpd  %ymm3, %ymm11, %ymm12       /* c2*U1 */
        vaddpd  %ymm12, %ymm13, %ymm13      /* c1*U0 + c2*U1 */
        vmovupd 48(%rcx), %ymm10            /* right face: (mx,my,mz,E) */
        vsubpd  8(%rcx), %ymm10, %ymm10     /* minus left face: right-left */
        vmulpd  %ymm0, %ymm10, %ymm10       /* k * (right-left) */
        vsubpd  %ymm10, %ymm13, %ymm13      /* combined (mx,my,mz,E) */
        vbroadcastsd %xmm9, %ymm14          /* new density broadcast */
        vdivpd  %ymm14, %ymm13, %ymm13      /* (vx,vy,vz,E) per unit mass */

        /*
         * ---- clamp total energy and compute internal energy ----
         * E_new = max(lane3, smalle)
         * e_new = max(E_new - 0.5*(vx^2+vy^2+vz^2), smalle)
         */
        vextractf128 $1, %ymm13, %xmm4      /* (vz, E/rho) */
        vextractf128 $0, %ymm13, %xmm8      /* (vx, vy) */
        vshufpd  $0, %xmm4, %xmm4, %xmm10   /* vz in both lanes */
        vunpckhpd %xmm4, %xmm4, %xmm4       /* E/rho in both lanes */
        vmaxsd  %xmm6, %xmm4, %xmm4         /* new total energy >= smalle */
        vmulpd  %xmm8, %xmm8, %xmm8         /* vx^2, vy^2 */
        vhaddpd %xmm8, %xmm8, %xmm8         /* vx^2 + vy^2 */
        vmulsd  %xmm10, %xmm10, %xmm10      /* vz^2 */
        vaddsd  %xmm10, %xmm8, %xmm8        /* |v|^2 */
        vmulsd  %xmm1, %xmm8, %xmm8         /* 0.5 * |v|^2 */
        vsubsd  %xmm8, %xmm4, %xmm8         /* E_new - 0.5*|v|^2 */
        vmaxsd  %xmm6, %xmm8, %xmm8         /* new internal energy >= smalle */

        /* lane 3 of the store vector must be the clamped total energy */
        vbroadcastsd %xmm4, %ymm14
        vblendpd $8, %ymm14, %ymm13, %ymm13 /* (vx,vy,vz,E_new) */

        vmovsd  %xmm9, (%rdx)               /* s[6i+0] = new density */
        vmovupd %ymm13, 8(%rdx)             /* s[6i+1..4] = vx,vy,vz,E */
        vmovsd  %xmm8, 40(%rdx)             /* s[6i+5] = internal energy */

        addq    $48, %rsi                   /* s0 += 6 doubles */
        addq    $48, %rdx                   /* s  += 6 doubles */
        addq    $40, %rcx                   /* flux += 5 doubles (one face) */
        dec     %r10
        jnz     .Lloop

        vzeroupper
        ret
.Lsize_spark_rkupdate:
        .size spark_rkupdate, .Lsize_spark_rkupdate - spark_rkupdate

        .section .rodata
        .align 8
.Lhalf:
        .double 0.5
