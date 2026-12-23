    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

/*
 * void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
 *                     double dt, double dx, double c1, double c2, double c3,
 *                     double smalldens, double smalle)
 *
 * rdi = n
 * rsi = s0
 * rdx = s
 * rcx = flux
 * xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
 * xmm5 = smalldens, xmm6 = smalle
 */
spark_rkupdate:
    .cfi_startproc
    testq   %rdi, %rdi
    jle     .Ldone

    vdivsd  %xmm1, %xmm0, %xmm0          /* r = dt/dx */

    /* broadcast scalars */
    vbroadcastsd %xmm2, %ymm12           /* c1 */
    vbroadcastsd %xmm3, %ymm13           /* c2 */
    vbroadcastsd %xmm4, %ymm14           /* c3 */
    vbroadcastsd %xmm0, %ymm15           /* r  */
    /* xmm5 = smalldens, xmm6 = smalle (scalars, kept in low lanes) */

    vmovsd   .Lhalf(%rip), %xmm11        /* 0.5 */

    /* loop counter: rdi = n, rax = i */
    xorl    %eax, %eax

.Lloop:
    /* ---- load s0 cell: a[0..4] ---- */
    vmovsd  0(%rsi), %xmm7               /* rho0 */
    vmulsd  8(%rsi), %xmm7, %xmm8        /* rho0*vx0 */
    vmulsd  16(%rsi), %xmm7, %xmm9       /* rho0*vy0 */
    vmulsd  24(%rsi), %xmm7, %xmm10      /* rho0*vz0 */
    vmulsd  32(%rsi), %xmm7, %xmm1       /* rho0*e0  */

    /* pack u0 into ymm0 = [u0_0,u0_1,u0_2,u0_3], xmm1 = u0_4 */
    vunpcklpd %xmm8, %xmm7, %xmm7        /* [u0_0, u0_1] */
    vunpcklpd %xmm10, %xmm9, %xmm9       /* [u0_2, u0_3] */
    vinsertf128 $1, %xmm9, %ymm7, %ymm0

    /* ---- load s cell: b[0..4] ---- */
    vmovsd  0(%rdx), %xmm7               /* rhos */
    vmulsd  8(%rdx), %xmm7, %xmm8
    vmulsd  16(%rdx), %xmm7, %xmm9
    vmulsd  24(%rdx), %xmm7, %xmm10
    vmulsd  32(%rdx), %xmm7, %xmm2       /* rhos*es */

    vunpcklpd %xmm8, %xmm7, %xmm7
    vunpcklpd %xmm10, %xmm9, %xmm9
    vinsertf128 $1, %xmm9, %ymm7, %ymm3  /* us[0..3] */

    /* ---- flux differences ---- */
    vmovupd 0(%rcx), %ymm4               /* fl[0..3] */
    vmovupd 40(%rcx), %ymm7              /* fr[0..3] */
    vsubpd  %ymm4, %ymm7, %ymm7          /* fr-fl (0..3) */
    vmovsd  32(%rcx), %xmm4              /* fl[4] */
    vmovsd  72(%rcx), %xmm8              /* fr[4] */
    vsubsd  %xmm4, %xmm8, %xmm8          /* fr[4]-fl[4] */

    /* u = c1*u0 + c2*us - c3*(r*(fr-fl)) */
    vmulpd  %ymm12, %ymm0, %ymm0         /* c1*u0 */
    vmulpd  %ymm13, %ymm3, %ymm3         /* c2*us */
    vaddpd  %ymm3, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm7, %ymm7         /* r*(fr-fl) */
    vmulpd  %ymm14, %ymm7, %ymm7         /* c3*r*(fr-fl) */
    vsubpd  %ymm7, %ymm0, %ymm0          /* u[0..3] */

    vmulsd  %xmm12, %xmm1, %xmm1         /* c1*u0_4 */
    vmulsd  %xmm13, %xmm2, %xmm2         /* c2*us_4 */
    vaddsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm15, %xmm8, %xmm8
    vmulsd  %xmm14, %xmm8, %xmm8
    vsubsd  %xmm8, %xmm1, %xmm1          /* u[4] */

    /* rho = max(u[0], smalldens)  (C: u[0] > smalldens ? u[0] : smalldens) */
    vmaxsd  %xmm5, %xmm0, %xmm7          /* xmm7 = rho */

    /* divide u[1..3] and u[4] by rho */
    vbroadcastsd %xmm7, %ymm9
    vdivpd  %ymm9, %ymm0, %ymm0          /* [-, vx, vy, vz] */
    vdivsd  %xmm7, %xmm1, %xmm1          /* e (before clamp) */

    /* e = max(smalle, e) : smalle > e ? smalle : e  => max */
    vmaxsd  %xmm6, %xmm1, %xmm1          /* e */

    /* extract vx, vy, vz */
    vextractf128 $1, %ymm0, %xmm3        /* [vy, vz] */
    vpermilpd $1, %xmm0, %xmm2           /* vx in low */
    vpermilpd $1, %xmm3, %xmm4           /* vz in low */

    /* ei = e - 0.5*(vx^2+vy^2+vz^2) */
    vmulsd  %xmm2, %xmm2, %xmm8          /* vx^2 */
    vmulsd  %xmm3, %xmm3, %xmm9          /* vy^2 */
    vaddsd  %xmm9, %xmm8, %xmm8
    vmulsd  %xmm4, %xmm4, %xmm9          /* vz^2 */
    vaddsd  %xmm9, %xmm8, %xmm8
    vmulsd  %xmm11, %xmm8, %xmm8         /* 0.5*(...) */
    vsubsd  %xmm8, %xmm1, %xmm8          /* ei */
    vmaxsd  %xmm6, %xmm8, %xmm8          /* max(ei, smalle) */

    /* ---- store ---- */
    vmovsd  %xmm7, 0(%rdx)               /* dens */
    vmovsd  %xmm2, 8(%rdx)               /* velx */
    vmovsd  %xmm3, 16(%rdx)              /* vely */
    vmovsd  %xmm4, 24(%rdx)              /* velz */
    vmovsd  %xmm1, 32(%rdx)              /* ener */
    vmovsd  %xmm8, 40(%rdx)              /* eint */

    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    addq    $1, %rax
    cmpq    %rdi, %rax
    jl      .Lloop

    vzeroupper
.Ldone:
    ret
    .cfi_endproc
    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
