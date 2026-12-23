/*
 * void spark_rkupdate(long n, const double *s0, double *s,
 *                     const double *flux,
 *                     double dt, double dx,
 *                     double c1, double c2, double c3,
 *                     double smalldens, double smalle);
 *
 * System V AMD64 argument mapping
 *   %rdi  n          %rsi  s0        %rdx  s        %rcx  flux
 *   %xmm0 dt         %xmm1 dx
 *   %xmm2 c1         %xmm3 c2        %xmm4 c3
 *   %xmm5 smalldens  %xmm6 smalle
 *
 * s0, s : 6 doubles/cell (DENS,VELX,VELY,VELZ,ENER,EINT)
 * flux  : 5 doubles/face (mass, x-mom, y-mom, z-mom, energy), n+1 faces
 *
 * Per cell:  u[v] = c1*u0[v] + c2*us[v] + c3*(-r*(fr[v]-fl[v])),  r = dt/dx
 *            with u0[0]=a[0], us[0]=b[0] and the remaining components being
 *            density*quantity.  Note c3*(-x) == -(c3*x) exactly in IEEE-754,
 *            so the flux term is subtracted, which keeps the rounding order
 *            identical to the C code.
 *
 * Reads:  no AVX-512; AVX only.
 */

    .text
    .p2align 4
    .globl   spark_rkupdate
    .type    spark_rkupdate, @function
spark_rkupdate:

    subq    $64, %rsp

    vmovsd  %xmm5, 0(%rsp)              /* smalldens                            */
    vmovsd  %xmm6, 8(%rsp)              /* smalle                               */

    vdivsd  %xmm1, %xmm0, %xmm7         /* r = dt / dx                          */

    vbroadcastsd %xmm7, %ymm12          /* { r,  r,  r,  r }                     */
    vbroadcastsd %xmm2, %ymm13          /* { c1, c1, c1, c1 }                    */
    vbroadcastsd %xmm3, %ymm14          /* { c2, c2, c2, c2 }                    */
    vbroadcastsd %xmm4, %ymm15          /* { c3, c3, c3, c3 }                    */

    testq   %rdi, %rdi
    jz      .Ldone

    .p2align 4
.Lloop:
    /* ---- gather one cell: a = s0+6i, b = s+6i, fl = flux+5i, fr = flux+5(i+1) */
    vmovupd  0(%rsi), %ymm0             /* a[0..3]                              */
    vmovupd  0(%rdx), %ymm2             /* b[0..3]                              */
    vmovupd  0(%rcx), %ymm4             /* fl[0..3]                             */
    vmovupd  40(%rcx), %ymm6            /* fr[0..3]                             */
    vmovsd   32(%rcx), %xmm5            /* fl[4]                                */
    vmovsd   72(%rcx), %xmm7            /* fr[4]                                */

    /* ---- u0[0..3] = { a0, a0*a1, a0*a2, a0*a3 }, u0[4] = a0*a4 ------------- */
    vbroadcastsd 0(%rsi), %ymm8
    vmulpd   %ymm8, %ymm0, %ymm8
    vblendpd $1, %ymm0, %ymm8, %ymm8    /* lane 0 stays a0                      */
    vmulsd   32(%rsi), %xmm0, %xmm9     /* a[0]*a[4]                            */

    /* ---- us[0..3] = { b0, b0*b1, b0*b2, b0*b3 }, us[4] = b0*b4 ------------- */
    vbroadcastsd 0(%rdx), %ymm10
    vmulpd   %ymm10, %ymm2, %ymm10
    vblendpd $1, %ymm2, %ymm10, %ymm10
    vmulsd   32(%rdx), %xmm2, %xmm11    /* b[0]*b[4]                            */

    /* ---- w = c3 * (r * (fr - fl))  ---------------------------------------- */
    vsubpd   %ymm4, %ymm6, %ymm4
    vmulpd   %ymm12, %ymm4, %ymm4
    vmulpd   %ymm15, %ymm4, %ymm4
    vsubsd   %xmm5, %xmm7, %xmm5
    vmulsd   %xmm12, %xmm5, %xmm5
    vmulsd   %xmm15, %xmm5, %xmm5

    /* ---- u = c1*u0 + c2*us - w                                            --- */
    vmulpd   %ymm13, %ymm8, %ymm8       /* c1 * u0[0..3]                        */
    vmulpd   %ymm14, %ymm10, %ymm10     /* c2 * us[0..3]                        */
    vaddpd   %ymm10, %ymm8, %ymm0
    vsubpd   %ymm4, %ymm0, %ymm0        /* u[0..3]                              */

    vmulsd   %xmm13, %xmm9, %xmm9       /* c1 * u0[4]                           */
    vmulsd   %xmm14, %xmm11, %xmm11     /* c2 * us[4]                           */
    vaddsd   %xmm11, %xmm9, %xmm9
    vsubsd   %xmm5, %xmm9, %xmm9        /* u[4]                                 */

    /* ---- rho = max(u[0], smalldens); e = u[4]/rho; e = max(e, smalle) ----- */
    vextractf128 $0, %ymm0, %xmm8       /* [u[0], u[1]]                         */
    vmaxsd   0(%rsp), %xmm8, %xmm8      /* rho                                  */
    vbroadcastsd %xmm8, %ymm10
    vdivpd   %ymm10, %ymm0, %ymm1       /* [ u0/rho, vx, vy, vz ]               */
    vdivsd   %xmm8, %xmm9, %xmm9        /* e = u[4]/rho                         */
    vmaxsd   8(%rsp), %xmm9, %xmm9      /* e  = max(e,  smalle)                 */

    /* ---- ei = max(e - 0.5*(vx*vx + vy*vy + vz*vz), smalle) ---------------- */
    vmovupd  %ymm1, 32(%rsp)            /* scratch: [ .., vx, vy, vz ]          */
    vmovsd   40(%rsp), %xmm4            /* vx                                   */
    vmovsd   48(%rsp), %xmm5            /* vy                                   */
    vmovsd   56(%rsp), %xmm6            /* vz                                   */

    vmulsd   %xmm4, %xmm4, %xmm2        /* vx*vx                                */
    vmulsd   %xmm5, %xmm5, %xmm3        /* vy*vy                                */
    vmulsd   %xmm6, %xmm6, %xmm7        /* vz*vz                                */
    vaddsd   %xmm3, %xmm2, %xmm2        /* vx*vx + vy*vy                        */
    vaddsd   %xmm7, %xmm2, %xmm2        /* + vz*vz                              */
    vmulsd   .Lhalf(%rip), %xmm2, %xmm2 /* 0.5 * (...)                          */
    vsubsd   %xmm2, %xmm9, %xmm11       /* ei = e - 0.5*(...)                   */
    vmaxsd   8(%rsp), %xmm11, %xmm11    /* ei = max(ei, smalle)                 */

    /* ---- store the new state of cell i ----------------------------------- */
    vmovsd   %xmm8,  0(%rdx)            /* DENS                                 */
    vmovsd   %xmm4,  8(%rdx)            /* VELX                                 */
    vmovsd   %xmm5, 16(%rdx)            /* VELY                                 */
    vmovsd   %xmm6, 24(%rdx)            /* VELZ                                 */
    vmovsd   %xmm9, 32(%rdx)            /* ENER                                 */
    vmovsd   %xmm11, 40(%rdx)           /* EINT                                 */

    /* ---- next cell ------------------------------------------------------- */
    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jnz     .Lloop

.Ldone:
    vzeroupper
    addq    $64, %rsp
    ret

    .size    spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align   8
.Lhalf:
    .double  0.5

    .section .note.GNU-stack,"",@progbits
