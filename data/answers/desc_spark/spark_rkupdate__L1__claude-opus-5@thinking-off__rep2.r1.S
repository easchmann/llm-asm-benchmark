        .text
        .globl  spark_rkupdate
        .type   spark_rkupdate, @function

/*  void spark_rkupdate(long n, const double *s0, double *s,
 *                      const double *flux, double dt, double dx,
 *                      double c1, double c2, double c3,
 *                      double smalldens, double smalle)
 *
 *  rdi  = n
 *  rsi  = s0
 *  rdx  = s
 *  rcx  = flux
 *  xmm0 = dt
 *  xmm1 = dx
 *  xmm2 = c1
 *  xmm3 = c2
 *  xmm4 = c3
 *  xmm5 = smalldens
 *  xmm6 = smalle
 *
 *  s0/s : 6 doubles per cell  (rho, vx, vy, vz, E, e)
 *  flux : 5 doubles per face  (mass, mx, my, mz, energy)
 *
 *  W[k] = c1*U0[k] + c2*Us[k] + coef*(flux[i+1][k] - flux[i][k])
 *  with coef = -(c3*dt/dx)
 *
 *  Scalar SSE2/AVX implementation: no loads or stores outside the
 *  described arrays, no register aliasing between the live constants
 *  and the per-iteration scratch values.
 *
 *  Persistent registers inside the loop:
 *      xmm10 = c1
 *      xmm11 = c2
 *      xmm12 = coef = -(c3*dt/dx)
 *      xmm13 = smalldens
 *      xmm14 = smalle
 *      xmm15 = 0.5
 */
spark_rkupdate:
        testq   %rdi, %rdi
        jle     .Lret

        /* ---- build the constants ---- */
        vdivsd  %xmm1, %xmm0, %xmm7     /* dt/dx            */
        vmulsd  %xmm4, %xmm7, %xmm7     /* c3*dt/dx         */
        vxorpd  %xmm8, %xmm8, %xmm8
        vsubsd  %xmm7, %xmm8, %xmm12    /* coef = -(c3*dt/dx) */

        vmovapd %xmm2, %xmm10           /* c1               */
        vmovapd %xmm3, %xmm11           /* c2               */
        vmovapd %xmm5, %xmm13           /* smalldens        */
        vmovapd %xmm6, %xmm14           /* smalle           */
        vmovsd  .LC_half(%rip), %xmm15  /* 0.5              */

        .p2align 4
.Lloop:
        /* ---------------- component 0 : density ---------------- */
        vmovsd  (%rsi), %xmm0           /* rho0 = U0[0]            */
        vmovsd  (%rdx), %xmm1           /* rho  = Us[0]            */
        vmovsd  40(%rcx), %xmm2         /* flux[i+1][0]            */
        vsubsd  (%rcx), %xmm2, %xmm2    /* dF[0]                   */

        vmulsd  %xmm10, %xmm0, %xmm3    /* c1*U0[0]                */
        vmulsd  %xmm11, %xmm1, %xmm4    /* c2*Us[0]                */
        vmulsd  %xmm12, %xmm2, %xmm5    /* coef*dF[0]              */
        vaddsd  %xmm4, %xmm3, %xmm3
        vaddsd  %xmm5, %xmm3, %xmm3     /* W[0]                    */
        vmaxsd  %xmm13, %xmm3, %xmm3    /* rho' = max(W0,smalldens)*/

        /* ---------------- component 1 : x-momentum ---------------- */
        vmovsd  8(%rsi), %xmm4
        vmulsd  %xmm0, %xmm4, %xmm4     /* rho0*vx0                */
        vmovsd  8(%rdx), %xmm5
        vmulsd  %xmm1, %xmm5, %xmm5     /* rho*vx                  */
        vmovsd  48(%rcx), %xmm6
        vsubsd  8(%rcx), %xmm6, %xmm6   /* dF[1]                   */
        vmulsd  %xmm10, %xmm4, %xmm4
        vmulsd  %xmm11, %xmm5, %xmm5
        vmulsd  %xmm12, %xmm6, %xmm6
        vaddsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm6, %xmm4, %xmm4     /* W[1]                    */
        vdivsd  %xmm3, %xmm4, %xmm4     /* vx' = W[1]/rho'         */

        /* ---------------- component 2 : y-momentum ---------------- */
        vmovsd  16(%rsi), %xmm5
        vmulsd  %xmm0, %xmm5, %xmm5     /* rho0*vy0                */
        vmovsd  16(%rdx), %xmm6
        vmulsd  %xmm1, %xmm6, %xmm6     /* rho*vy                  */
        vmovsd  56(%rcx), %xmm7
        vsubsd  16(%rcx), %xmm7, %xmm7  /* dF[2]                   */
        vmulsd  %xmm10, %xmm5, %xmm5
        vmulsd  %xmm11, %xmm6, %xmm6
        vmulsd  %xmm12, %xmm7, %xmm7
        vaddsd  %xmm6, %xmm5, %xmm5
        vaddsd  %xmm7, %xmm5, %xmm5     /* W[2]                    */
        vdivsd  %xmm3, %xmm5, %xmm5     /* vy' = W[2]/rho'         */

        /* ---------------- component 3 : z-momentum ---------------- */
        vmovsd  24(%rsi), %xmm6
        vmulsd  %xmm0, %xmm6, %xmm6     /* rho0*vz0                */
        vmovsd  24(%rdx), %xmm7
        vmulsd  %xmm1, %xmm7, %xmm7     /* rho*vz                  */
        vmovsd  64(%rcx), %xmm8
        vsubsd  24(%rcx), %xmm8, %xmm8  /* dF[3]                   */
        vmulsd  %xmm10, %xmm6, %xmm6
        vmulsd  %xmm11, %xmm7, %xmm7
        vmulsd  %xmm12, %xmm8, %xmm8
        vaddsd  %xmm7, %xmm6, %xmm6
        vaddsd  %xmm8, %xmm6, %xmm6     /* W[3]                    */
        vdivsd  %xmm3, %xmm6, %xmm6     /* vz' = W[3]/rho'         */

        /* ---------------- component 4 : total energy ---------------- */
        vmovsd  32(%rsi), %xmm7
        vmulsd  %xmm0, %xmm7, %xmm7     /* rho0*E0                 */
        vmovsd  32(%rdx), %xmm8
        vmulsd  %xmm1, %xmm8, %xmm8     /* rho*E                   */
        vmovsd  72(%rcx), %xmm9
        vsubsd  32(%rcx), %xmm9, %xmm9  /* dF[4]                   */
        vmulsd  %xmm10, %xmm7, %xmm7
        vmulsd  %xmm11, %xmm8, %xmm8
        vmulsd  %xmm12, %xmm9, %xmm9
        vaddsd  %xmm8, %xmm7, %xmm7
        vaddsd  %xmm9, %xmm7, %xmm7     /* W[4]                    */
        vdivsd  %xmm3, %xmm7, %xmm7     /* W[4]/rho'               */
        vmaxsd  %xmm14, %xmm7, %xmm7    /* E' = max(.,smalle)      */

        /* ---------------- internal energy ---------------- */
        vmulsd  %xmm4, %xmm4, %xmm0     /* vx'^2                   */
        vmulsd  %xmm5, %xmm5, %xmm1     /* vy'^2                   */
        vaddsd  %xmm1, %xmm0, %xmm0
        vmulsd  %xmm6, %xmm6, %xmm1     /* vz'^2                   */
        vaddsd  %xmm1, %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0    /* 0.5*(v^2)               */
        vsubsd  %xmm0, %xmm7, %xmm0     /* E' - KE                 */
        vmaxsd  %xmm14, %xmm0, %xmm0    /* e'                      */

        /* ---------------- store ---------------- */
        vmovsd  %xmm3, (%rdx)           /* rho'                    */
        vmovsd  %xmm4, 8(%rdx)          /* vx'                     */
        vmovsd  %xmm5, 16(%rdx)         /* vy'                     */
        vmovsd  %xmm6, 24(%rdx)         /* vz'                     */
        vmovsd  %xmm7, 32(%rdx)         /* E'                      */
        vmovsd  %xmm0, 40(%rdx)         /* e'                      */

        addq    $48, %rsi
        addq    $48, %rdx
        addq    $40, %rcx
        decq    %rdi
        jne     .Lloop

.Lret:
        vzeroupper
        ret
        .size   spark_rkupdate, .-spark_rkupdate

        .section        .rodata
        .align  8
.LC_half:
        .quad   0x3fe0000000000000      /* 0.5 */

        .section        .note.GNU-stack,"",@progbits
