    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

/*
 * void spark_rkupdate(long n, const double *s0, double *s,
 *                     const double *flux, double dt, double dx,
 *                     double c1, double c2, double c3,
 *                     double smalldens, double smalle)
 *
 * n     : rdi
 * s0    : rsi
 * s     : rdx
 * flux  : rcx
 * dt    : xmm0
 * dx    : xmm1
 * c1    : xmm2
 * c2    : xmm3
 * c3    : xmm4
 * smalldens : xmm5
 * smalle    : xmm6
 */
spark_rkupdate:
    testq   %rdi, %rdi
    jle     .Lret

    /* k = -(c3 * dt/dx) */
    vdivsd  %xmm1, %xmm0, %xmm0         /* r = dt/dx */
    vmulsd  %xmm4, %xmm0, %xmm0         /* c3*r */
    vxorpd  %xmm1, %xmm1, %xmm1
    vsubsd  %xmm0, %xmm1, %xmm0         /* -(c3*r) */

    vbroadcastsd %xmm2, %ymm12          /* c1        (xmm12 = c1) */
    vbroadcastsd %xmm3, %ymm13          /* c2        (xmm13 = c2) */
    vbroadcastsd %xmm0, %ymm14          /* -(c3*r)   (xmm14 = k)  */
    vmovapd %xmm5, %xmm10               /* smalldens */
    vmovapd %xmm6, %xmm11               /* smalle    */

    movq    $0x3FE0000000000000, %r9
    vmovq   %r9, %xmm15                 /* 0.5 */

    xorl    %r8d, %r8d                  /* i = 0 */

.Lloop:
    /* a = s0 + 48*i, b = s + 48*i, fl = flux + 40*i, fr = fl + 40 */
    leaq    (%r8,%r8,2), %r9
    shlq    $4, %r9
    leaq    (%rsi,%r9), %r10            /* a */
    leaq    (%rdx,%r9), %r11            /* b */
    leaq    (%r8,%r8,4), %r9
    shlq    $3, %r9
    leaq    (%rcx,%r9), %r9             /* fl */

    /* --- conserved vector, components 0..3 --- */
    vbroadcastsd 0(%r10), %ymm2         /* rho0 in all lanes */
    vmovupd 0(%r10), %ymm3              /* rho0, vx0, vy0, vz0 */
    vmulpd  %ymm2, %ymm3, %ymm3
    vblendpd $0x1, %ymm2, %ymm3, %ymm3  /* rho0, rho0*vx0, rho0*vy0, rho0*vz0 */

    vbroadcastsd 0(%r11), %ymm4         /* rhos in all lanes */
    vmovupd 0(%r11), %ymm5              /* rhos, vxs, vys, vzs */
    vmulpd  %ymm4, %ymm5, %ymm5
    vblendpd $0x1, %ymm4, %ymm5, %ymm5  /* us[0..3] */

    vmovupd 40(%r9), %ymm6              /* fr[0..3] */
    vsubpd  0(%r9), %ymm6, %ymm6        /* fr - fl */

    vmulpd  %ymm12, %ymm3, %ymm3        /* c1*u0 */
    vmulpd  %ymm13, %ymm5, %ymm5        /* c2*us */
    vaddpd  %ymm5, %ymm3, %ymm3
    vmulpd  %ymm14, %ymm6, %ymm6        /* k*(fr-fl) */
    vaddpd  %ymm6, %ymm3, %ymm3         /* u[0..3] */

    /* --- conserved component 4 (energy), scalar --- */
    vmovsd  0(%r10), %xmm7
    vmulsd  32(%r10), %xmm7, %xmm7      /* rho0 * E0 */
    vmovsd  0(%r11), %xmm8
    vmulsd  32(%r11), %xmm8, %xmm8      /* rhos * Es */
    vmovsd  72(%r9), %xmm9
    vsubsd  32(%r9), %xmm9, %xmm9       /* fr[4]-fl[4] */
    vmulsd  %xmm12, %xmm7, %xmm7
    vmulsd  %xmm13, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vmulsd  %xmm14, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm7, %xmm7         /* u[4] */

    /* rho = (u[0] > smalldens) ? u[0] : smalldens  == max(u0, smalldens)
       (NaN cannot occur with positive densities; maxsd matches the
        C ternary for all ordered inputs) */
    vmaxsd  %xmm10, %xmm3, %xmm0        /* xmm0 = rho */

    /* divide: vx,vy,vz = u[1..3]/rho (lane 0 computed but discarded) */
    vbroadcastsd %xmm0, %ymm1
    vdivpd  %ymm1, %ymm3, %ymm2         /* _, vx, vy, vz */
    vdivsd  %xmm0, %xmm7, %xmm7         /* e = u[4]/rho */

    /* e = smalle > e ? smalle : e  == max(e, smalle) */
    vmaxsd  %xmm11, %xmm7, %xmm7

    /* ei = e - 0.5*(vx^2 + vy^2 + vz^2) */
    vmulpd  %ymm2, %ymm2, %ymm4         /* _, vx^2, vy^2, vz^2 */
    vextractf128 $1, %ymm4, %xmm5       /* vy^2, vz^2 */
    vunpckhpd %xmm4, %xmm4, %xmm6       /* vx^2 */
    vaddsd  %xmm6, %xmm5, %xmm6         /* vy^2 + vx^2 */
    vunpckhpd %xmm5, %xmm5, %xmm5       /* vz^2 */
    vaddsd  %xmm5, %xmm6, %xmm6         /* sum of squares */
    vmulsd  %xmm15, %xmm6, %xmm6        /* 0.5*sum */
    vsubsd  %xmm6, %xmm7, %xmm8         /* ei */
    vmaxsd  %xmm11, %xmm8, %xmm8        /* max(ei, smalle) */

    /* store b[0..3] = rho, vx, vy, vz ; b[4] = e ; b[5] = ei */
    vblendpd $0x1, %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, 0(%r11)
    vmovsd  %xmm7, 32(%r11)
    vmovsd  %xmm8, 40(%r11)

    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lloop

.Lret:
    vzeroupper
    ret
    .size spark_rkupdate, .-spark_rkupdate
