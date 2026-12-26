        .text
        .globl  spark_rkupdate
        .type   spark_rkupdate, @function

/*  void spark_rkupdate(long n, const double *s0, double *s,
 *                      const double *flux, double dt, double dx,
 *                      double c1, double c2, double c3,
 *                      double smalldens, double smalle)
 *
 *  rdi = n        rsi = s0      rdx = s       rcx = flux
 *  xmm0 = dt      xmm1 = dx     xmm2 = c1     xmm3 = c2
 *  xmm4 = c3      xmm5 = smalldens            xmm6 = smalle
 *
 *  AVX only (no FMA, no AVX-512).
 *
 *  Layout: s0/s have 6 doubles per cell (rho, vx, vy, vz, E, e),
 *          flux has 5 doubles per face (mass, mx, my, mz, energy).
 */
spark_rkupdate:
        testq   %rdi, %rdi
        jle     .Lret

/* ---- coef = -(c3 * dt / dx), broadcast the constants ---- */
        vdivsd          %xmm1, %xmm0, %xmm0     /* dt/dx                */
        vmulsd          %xmm4, %xmm0, %xmm0     /* c3*dt/dx             */
        vxorpd          %xmm7, %xmm7, %xmm7
        vsubsd          %xmm0, %xmm7, %xmm7     /* coef                 */

        vbroadcastsd    %xmm2, %ymm8            /* c1   x4              */
        vbroadcastsd    %xmm3, %ymm9            /* c2   x4              */
        vbroadcastsd    %xmm7, %ymm10           /* coef x4              */
        vmovapd         %xmm2, %xmm11           /* c1        (scalar)   */
        vmovapd         %xmm3, %xmm12           /* c2        (scalar)   */
        vmovapd         %xmm7, %xmm13           /* coef      (scalar)   */
        vmovapd         %xmm5, %xmm14           /* smalldens            */
        vmovapd         %xmm6, %xmm15           /* smalle               */
        vmovsd          .LC_half(%rip), %xmm7   /* 0.5                  */

        .p2align 4
.Lloop:
/* -------- components 1..4 : momenta and total energy density -------- */
        vbroadcastsd    (%rsi), %ymm0           /* rho0                 */
        vmulpd          8(%rsi), %ymm0, %ymm0   /* U0[1..4]             */
        vbroadcastsd    (%rdx), %ymm1           /* rho                  */
        vmulpd          8(%rdx), %ymm1, %ymm1   /* Us[1..4]             */
        vmovupd         48(%rcx), %ymm2         /* flux[i+1][1..4]      */
        vsubpd          8(%rcx), %ymm2, %ymm2   /* dF[1..4]             */

        vmulpd          %ymm8,  %ymm0, %ymm0    /* c1*U0                */
        vmulpd          %ymm9,  %ymm1, %ymm1    /* c2*Us                */
        vmulpd          %ymm10, %ymm2, %ymm2    /* coef*dF              */
        vaddpd          %ymm1,  %ymm0, %ymm0
        vaddpd          %ymm2,  %ymm0, %ymm0    /* W[1..4]              */

/* -------- component 0 : density -------- */
        vmovsd          (%rsi), %xmm3           /* rho0                 */
        vmovsd          (%rdx), %xmm4           /* rho                  */
        vmovsd          40(%rcx), %xmm5         /* flux[i+1][0]         */
        vsubsd          (%rcx), %xmm5, %xmm5    /* dF[0]                */
        vmulsd          %xmm11, %xmm3, %xmm3
        vmulsd          %xmm12, %xmm4, %xmm4
        vmulsd          %xmm13, %xmm5, %xmm5
        vaddsd          %xmm4,  %xmm3, %xmm3
        vaddsd          %xmm5,  %xmm3, %xmm3    /* W[0]                 */

        vmaxsd          %xmm14, %xmm3, %xmm3    /* rho' = max(W0, smalldens) */

/* -------- primitive variables -------- */
        vbroadcastsd    %xmm3, %ymm4
        vdivpd          %ymm4, %ymm0, %ymm0     /* vx', vy', vz', W4/rho' */

        vextractf128    $1, %ymm0, %xmm2        /* xmm2[0] = W4/rho'    */
        vmaxsd          %xmm15, %xmm2, %xmm2    /* E' = max(., smalle)  */

/* kinetic energy 0.5*(vx'^2 + vy'^2 + vz'^2) */
        vmulpd          %ymm0, %ymm0, %ymm1     /* squares of all four  */
        vextractf128    $1, %ymm1, %xmm5        /* xmm5[0] = vz'^2      */
        vunpckhpd       %xmm1, %xmm1, %xmm4     /* vy'^2                */
        vaddsd          %xmm4, %xmm1, %xmm6     /* vx'^2 + vy'^2        */
        vaddsd          %xmm5, %xmm6, %xmm6     /* + vz'^2              */
        vmulsd          %xmm7, %xmm6, %xmm6     /* * 0.5                */
        vsubsd          %xmm6, %xmm2, %xmm6     /* E' - KE              */
        vmaxsd          %xmm15, %xmm6, %xmm6    /* e'                   */

/* -------- store the six values of the cell -------- */
        vmovsd          %xmm3, (%rdx)           /* rho'                 */
        vmovupd         %xmm0, 8(%rdx)          /* vx', vy'             */
        vextractf128    $1, %ymm0, %xmm1
        vmovsd          %xmm1, 24(%rdx)         /* vz'                  */
        vmovsd          %xmm2, 32(%rdx)         /* E'                   */
        vmovsd          %xmm6, 40(%rdx)         /* e'                   */

        addq            $48, %rsi
        addq            $48, %rdx
        addq            $40, %rcx
        decq            %rdi
        jne             .Lloop

.Lret:
        vzeroupper
        ret
        .size   spark_rkupdate, .-spark_rkupdate

        .section        .rodata
        .align  8
.LC_half:
        .quad   0x3fe0000000000000      /* 0.5 */

        .section        .note.GNU-stack,"",@progbits
