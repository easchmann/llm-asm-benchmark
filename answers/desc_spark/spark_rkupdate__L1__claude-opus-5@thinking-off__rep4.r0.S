    .text
    .globl spark_rkupdate
    .type  spark_rkupdate, @function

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
    testq   %rdi, %rdi
    jle     .Ldone

    /* fac = -c3 * dt/dx */
    vdivsd  %xmm1, %xmm0, %xmm7         /* dt/dx */
    vmulsd  %xmm4, %xmm7, %xmm7         /* c3*dt/dx */
    vxorpd  %xmm8, %xmm8, %xmm8
    vsubsd  %xmm7, %xmm8, %xmm7         /* fac = -(c3*dt/dx) */

    /* broadcast scalars into ymm for vector use */
    vbroadcastsd %xmm2, %ymm12          /* c1 */
    vbroadcastsd %xmm3, %ymm13          /* c2 */
    vbroadcastsd %xmm7, %ymm14          /* fac */

    vmovsd  %xmm5, %xmm5, %xmm9         /* smalldens */
    vmovsd  %xmm6, %xmm6, %xmm10        /* smalle */

    /* constant 0.5 */
    movq    $0x3fe0000000000000, %rax
    vmovq   %rax, %xmm11

.Lloop:
    /* ---- load U0 = (rho0, rho0*vx0, rho0*vy0, rho0*vz0, rho0*E0) ---- */
    vmovsd      (%rsi), %xmm0                /* rho0 */
    vbroadcastsd (%rsi), %ymm1               /* rho0 x4 */
    vmovupd     8(%rsi), %ymm2               /* vx0, vy0, vz0, E0 */
    vmulpd      %ymm1, %ymm2, %ymm2          /* rho0*(vx0,vy0,vz0,E0) */

    /* ---- load Us = (rho, rho*vx, rho*vy, rho*vz, rho*E) ---- */
    vmovsd      (%rdx), %xmm3                /* rho */
    vbroadcastsd (%rdx), %ymm4
    vmovupd     8(%rdx), %ymm5               /* vx, vy, vz, E */
    vmulpd      %ymm4, %ymm5, %ymm5

    /* ---- flux differences ---- */
    /* flux[i] at rcx, flux[i+1] at rcx+40 */
    vmovsd      (%rcx), %xmm6                /* fl[0] */
    vmovupd     8(%rcx), %ymm7               /* fl[1..4] */
    vmovsd      40(%rcx), %xmm8              /* fr[0] */
    vmovupd     48(%rcx), %ymm15             /* fr[1..4] */
    vsubsd      %xmm6, %xmm8, %xmm8          /* dF0 */
    vsubpd      %ymm7, %ymm15, %ymm15        /* dF1..4 */

    /* ---- W = c1*U0 + c2*Us + fac*dF ---- */
    /* lane 0 (scalar) */
    vmulsd      %xmm12, %xmm0, %xmm0
    vmulsd      %xmm13, %xmm3, %xmm3
    vaddsd      %xmm3, %xmm0, %xmm0
    vmulsd      %xmm14, %xmm8, %xmm8
    vaddsd      %xmm8, %xmm0, %xmm0          /* W0 */

    /* lanes 1..4 (vector) */
    vmulpd      %ymm12, %ymm2, %ymm2
    vmulpd      %ymm13, %ymm5, %ymm5
    vaddpd      %ymm5, %ymm2, %ymm2
    vmulpd      %ymm14, %ymm15, %ymm15
    vaddpd      %ymm15, %ymm2, %ymm2         /* W1,W2,W3,W4 */

    /* ---- rho' = max(W0, smalldens) ---- */
    vmaxsd      %xmm9, %xmm0, %xmm0          /* rho' */

    /* ---- divide W1..W4 by rho' ---- */
    vbroadcastsd %xmm0, %ymm1
    vdivpd      %ymm1, %ymm2, %ymm2          /* vx', vy', vz', E'raw */

    /* ---- E' = max(E'raw, smalle) ---- */
    vextractf128 $1, %ymm2, %xmm4            /* [vz', E'raw] */
    vunpckhpd   %xmm4, %xmm4, %xmm5          /* E'raw */
    vmaxsd      %xmm10, %xmm5, %xmm5         /* E' */

    /* ---- kinetic = 0.5*(vx^2+vy^2+vz^2) ---- */
    vmulpd      %ymm2, %ymm2, %ymm6          /* vx^2, vy^2, vz^2, E^2 */
    vmovsd      %xmm6, %xmm7, %xmm7          /* vx^2 */
    vunpckhpd   %xmm6, %xmm6, %xmm8          /* vy^2 */
    vaddsd      %xmm8, %xmm7, %xmm7
    vunpcklpd   %xmm4, %xmm4, %xmm8          /* vz' dup */
    vmulsd      %xmm4, %xmm4, %xmm8          /* vz'^2 */
    vaddsd      %xmm8, %xmm7, %xmm7          /* sum of squares */
    vmulsd      %xmm11, %xmm7, %xmm7         /* 0.5*sum */

    /* ---- e' = max(E' - kinetic, smalle) ---- */
    vsubsd      %xmm7, %xmm5, %xmm7
    vmaxsd      %xmm10, %xmm7, %xmm7         /* e' */

    /* ---- store ---- */
    vmovsd      %xmm0, (%rdx)                /* rho' */
    /* vx', vy' from low half of ymm2 */
    vmovupd     %xmm2, 8(%rdx)
    vmovsd      %xmm4, 24(%rdx)              /* vz' */
    vmovsd      %xmm5, 32(%rdx)              /* E' */
    vmovsd      %xmm7, 40(%rdx)              /* e' */

    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jnz     .Lloop

.Ldone:
    vzeroupper
    ret

    .size   spark_rkupdate, .-spark_rkupdate
    .section .note.GNU-stack,"",@progbits
