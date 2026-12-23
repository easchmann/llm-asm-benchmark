/* spark_rkupdate: RK state update for a 1D sweep (6 vars/cell, 5 flux comps/face)
 *
 *   void spark_rkupdate(long n,            // rdi
 *                       const double *s0,  // rsi
 *                       double *s,         // rdx
 *                       const double *flux,// rcx
 *                       double dt,         // xmm0
 *                       double dx,         // xmm1
 *                       double c1,         // xmm2
 *                       double c2,         // xmm3
 *                       double c3,         // xmm4
 *                       double smalldens,  // xmm5
 *                       double smalle)     // xmm6
 *
 * AVX/AVX2 (no AVX-512, no FMA so the arithmetic matches the plain
 * multiply/add sequence of the reference formula).
 */

    .section .rodata
    .align 32
.LCnegzero:
    .quad 0x8000000000000000
    .quad 0x8000000000000000
.LChalf:
    .double 0.5

    .text
    .globl spark_rkupdate
    .type  spark_rkupdate, @function
spark_rkupdate:
    testq       %rdi, %rdi
    jle         .Ldone

    /* m = -(dt/dx) */
    vdivsd      %xmm1, %xmm0, %xmm0            /* dt/dx                 */
    vxorpd      .LCnegzero(%rip), %xmm0, %xmm0 /* -(dt/dx)              */

    vbroadcastsd %xmm0, %ymm11                 /* m   (broadcast)       */
    vbroadcastsd %xmm2, %ymm8                  /* c1  (broadcast)       */
    vbroadcastsd %xmm3, %ymm9                  /* c2  (broadcast)       */
    vbroadcastsd %xmm4, %ymm10                 /* c3  (broadcast)       */
    vmovapd     %xmm5, %xmm12                  /* smalldens             */
    vmovapd     %xmm6, %xmm13                  /* smalle                */
    vmovsd      .LChalf(%rip), %xmm14          /* 0.5                   */

    .align 16
.Lloop:
    /* ---- U0 = (rho0, rho0*vx0, rho0*vy0, rho0*vz0, rho0*E0) ---- */
    vmovupd     (%rsi), %ymm0                  /* rho0, vx0, vy0, vz0   */
    vbroadcastsd (%rsi), %ymm1                 /* rho0                  */
    vmulpd      %ymm1, %ymm0, %ymm0
    vblendpd    $1, %ymm1, %ymm0, %ymm0        /* lane0 <- rho0         */
    vmulsd      32(%rsi), %xmm1, %xmm2         /* rho0*E0               */

    /* ---- Us = (rho, rho*vx, rho*vy, rho*vz, rho*E) ---- */
    vmovupd     (%rdx), %ymm3                  /* rho, vx, vy, vz       */
    vbroadcastsd (%rdx), %ymm4                 /* rho                   */
    vmulpd      %ymm4, %ymm3, %ymm3
    vblendpd    $1, %ymm4, %ymm3, %ymm3        /* lane0 <- rho          */
    vmulsd      32(%rdx), %xmm4, %xmm5         /* rho*E                 */

    /* ---- flux difference: flux[i+1][k] - flux[i][k] ---- */
    vmovupd     40(%rcx), %ymm6                /* f(i+1)[0..3]          */
    vsubpd      (%rcx), %ymm6, %ymm6
    vmovsd      72(%rcx), %xmm7                /* f(i+1)[4]             */
    vsubsd      32(%rcx), %xmm7, %xmm7

    /* ---- W[0..3] = (c1*U0 + c2*Us) + c3*(m*df) ---- */
    vmulpd      %ymm8,  %ymm0, %ymm0
    vmulpd      %ymm9,  %ymm3, %ymm3
    vaddpd      %ymm3,  %ymm0, %ymm0
    vmulpd      %ymm11, %ymm6, %ymm6           /* m*df                  */
    vmulpd      %ymm10, %ymm6, %ymm6           /* c3*(m*df)             */
    vaddpd      %ymm6,  %ymm0, %ymm0

    /* ---- W[4] ---- */
    vmulsd      %xmm8,  %xmm2, %xmm2
    vmulsd      %xmm9,  %xmm5, %xmm5
    vaddsd      %xmm5,  %xmm2, %xmm2
    vmulsd      %xmm11, %xmm7, %xmm7
    vmulsd      %xmm10, %xmm7, %xmm7
    vaddsd      %xmm7,  %xmm2, %xmm2

    /* ---- rho' = max(W0, smalldens); v' = W[1..3]/rho' ---- */
    vmaxsd      %xmm12, %xmm0, %xmm1           /* rho'                  */
    vbroadcastsd %xmm1, %ymm4                  /* rho' broadcast        */
    vdivpd      %ymm4,  %ymm0, %ymm0           /* lanes 1..3 = v'       */
    vblendpd    $1, %ymm4, %ymm0, %ymm0        /* lane0 <- rho'         */
    vmovupd     %ymm0, (%rdx)                  /* store rho',vx',vy',vz'*/

    /* ---- E' = max(W4/rho', smalle) ---- */
    vdivsd      %xmm1,  %xmm2, %xmm2
    vmaxsd      %xmm13, %xmm2, %xmm2
    vmovsd      %xmm2, 32(%rdx)

    /* ---- e' = max(E' - 0.5*(vx'^2+vy'^2+vz'^2), smalle) ---- */
    vunpckhpd   %xmm0, %xmm0, %xmm6            /* vx'                   */
    vextractf128 $1, %ymm0, %xmm7              /* vy', vz'              */
    vmulsd      %xmm6, %xmm6, %xmm6            /* vx'^2                 */
    vmulsd      %xmm7, %xmm7, %xmm3            /* vy'^2                 */
    vaddsd      %xmm3, %xmm6, %xmm6
    vunpckhpd   %xmm7, %xmm7, %xmm7            /* vz'                   */
    vmulsd      %xmm7, %xmm7, %xmm7            /* vz'^2                 */
    vaddsd      %xmm7, %xmm6, %xmm6
    vmulsd      %xmm14, %xmm6, %xmm6           /* 0.5*|v'|^2            */
    vsubsd      %xmm6, %xmm2, %xmm6            /* E' - 0.5*|v'|^2       */
    vmaxsd      %xmm13, %xmm6, %xmm6
    vmovsd      %xmm6, 40(%rdx)

    /* ---- advance ---- */
    addq        $48, %rsi
    addq        $48, %rdx
    addq        $40, %rcx
    decq        %rdi
    jne         .Lloop

    vzeroupper
.Ldone:
    ret
    .size spark_rkupdate, .-spark_rkupdate
    .section .note.GNU-stack,"",@progbits
