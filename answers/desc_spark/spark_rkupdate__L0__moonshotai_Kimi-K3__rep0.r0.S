/* void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
 *                     double dt, double dx, double c1, double c2, double c3,
 *                     double smalldens, double smalle)
 *
 * rdi = n, rsi = s0, rdx = s, rcx = flux
 * xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
 * xmm5 = smalldens, xmm6 = smalle
 *
 * Per cell, lanes 0..3 hold v = DENS..VELZ; the ENER component is done
 * scalar in parallel.  Operation order follows the C code exactly.
 */
    .text
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function
spark_rkupdate:
    vdivsd       %xmm1, %xmm0, %xmm0        /* r = dt / dx */
    vbroadcastsd %xmm0, %ymm1               /* r */
    vbroadcastsd %xmm2, %ymm2               /* c1 */
    vbroadcastsd %xmm3, %ymm3               /* c2 */
    vbroadcastsd %xmm4, %ymm4               /* c3 */
    vmovapd      %xmm5, %xmm7               /* smalldens (scalar) */
    vbroadcastsd .LCneg(%rip), %ymm5        /* -0.0 sign mask */
    vbroadcastsd .LCone(%rip), %ymm0        /* 1.0 */

    xorl         %r8d, %r8d                 /* i = 0 */
    testq        %rdi, %rdi
    jle          .Ldone
.Lloop:
    /* ---- u0[v] = a[DENS] * a[v] (lane 0 multiplier forced to 1.0) ---- */
    vmovupd      (%rsi), %ymm8              /* a[0..3] */
    vbroadcastsd (%rsi), %ymm9              /* a[DENS] x4 */
    vblendpd     $1, %ymm0, %ymm9, %ymm9    /* [1, a0, a0, a0] */
    vmulpd       %ymm9, %ymm8, %ymm8        /* u0[0..3] */
    vmovsd       (%rsi), %xmm9              /* a[DENS] */
    vmovsd       32(%rsi), %xmm10           /* a[ENER] */
    vmulsd       %xmm10, %xmm9, %xmm10      /* u0[4] */

    /* ---- us[v] = b[DENS] * b[v] ---- */
    vmovupd      (%rdx), %ymm11             /* b[0..3] */
    vbroadcastsd (%rdx), %ymm12
    vblendpd     $1, %ymm0, %ymm12, %ymm12
    vmulpd       %ymm12, %ymm11, %ymm11     /* us[0..3] */
    vmovsd       (%rdx), %xmm12             /* b[DENS] */
    vmovsd       32(%rdx), %xmm13           /* b[ENER] */
    vmulsd       %xmm13, %xmm12, %xmm13     /* us[4] */

    /* ---- term = c3 * -(r * (fr - fl)) ---- */
    vmovupd      (%rcx), %ymm14             /* fl[0..3] */
    vmovupd      40(%rcx), %ymm15           /* fr[0..3] */
    vsubpd       %ymm14, %ymm15, %ymm15
    vmulpd       %ymm1, %ymm15, %ymm15
    vxorpd       %ymm5, %ymm15, %ymm15
    vmulpd       %ymm4, %ymm15, %ymm15      /* term[0..3] */

    vmovsd       32(%rcx), %xmm14           /* fl[4] */
    vmovsd       72(%rcx), %xmm12           /* fr[4] */
    vsubsd       %xmm14, %xmm12, %xmm12
    vmulsd       %xmm1, %xmm12, %xmm12
    vxorpd       %xmm5, %xmm12, %xmm12
    vmulsd       %xmm4, %xmm12, %xmm12      /* term[4] */

    /* ---- u = c1*u0 + c2*us + term ---- */
    vmulpd       %ymm2, %ymm8, %ymm8
    vmulpd       %ymm3, %ymm11, %ymm11
    vaddpd       %ymm11, %ymm8, %ymm8
    vaddpd       %ymm15, %ymm8, %ymm8       /* u[0..3] */

    vmulsd       %xmm10, %xmm2, %xmm10
    vmulsd       %xmm13, %xmm3, %xmm13
    vaddsd       %xmm13, %xmm10, %xmm10
    vaddsd       %xmm12, %xmm10, %xmm10     /* u[4] */

    /* ---- rho = max(u[0], smalldens) ---- */
    vmaxsd       %xmm7, %xmm8, %xmm9        /* rho */

    /* ---- velocities and total energy ---- */
    vbroadcastsd %xmm9, %ymm11
    vdivpd       %ymm11, %ymm8, %ymm11      /* [junk, vx, vy, vz] */
    vdivsd       %xmm9, %xmm10, %xmm12      /* u[4]/rho */
    vmaxsd       %xmm12, %xmm6, %xmm12      /* e = max(smalle, u4/rho) */

    /* ---- ei = e - 0.5*(vx^2 + vy^2 + vz^2) ---- */
    vunpckhpd    %xmm11, %xmm11, %xmm8      /* vx */
    vextractf128 $1, %ymm11, %xmm13         /* [vy, vz] */
    vmulsd       %xmm8, %xmm8, %xmm8        /* vx^2 */
    vmulsd       %xmm13, %xmm13, %xmm14     /* vy^2 */
    vaddsd       %xmm14, %xmm8, %xmm8       /* vx^2 + vy^2 */
    vunpckhpd    %xmm13, %xmm13, %xmm13     /* vz */
    vmulsd       %xmm13, %xmm13, %xmm13     /* vz^2 */
    vaddsd       %xmm13, %xmm8, %xmm8
    vmulsd       .LChalf(%rip), %xmm8, %xmm8
    vsubsd       %xmm8, %xmm12, %xmm13      /* ei */
    vmaxsd       %xmm13, %xmm6, %xmm13      /* eint = max(smalle, ei) */

    /* ---- store updated state ---- */
    vmovupd      %ymm11, (%rdx)             /* b[1..3] (b[0] fixed next) */
    vmovsd       %xmm9,  (%rdx)             /* b[DENS] = rho */
    vmovsd       %xmm12, 32(%rdx)           /* b[ENER] = e */
    vmovsd       %xmm13, 40(%rdx)           /* b[EINT] */

    addq         $48, %rsi
    addq         $48, %rdx
    addq         $40, %rcx
    incq         %r8
    cmpq         %rdi, %r8
    jb           .Lloop
.Ldone:
    vzeroupper
    ret
    .size   spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .balign 8
.LCone:
    .double 1.0
.LCneg:
    .double -0.0
.LChalf:
    .double 0.5
