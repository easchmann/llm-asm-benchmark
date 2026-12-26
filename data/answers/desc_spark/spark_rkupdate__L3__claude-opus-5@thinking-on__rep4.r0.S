/* spark_rkupdate: RK state update for a 1-D sweep.
 *
 * void spark_rkupdate(long n,                 %rdi
 *                     const double *s0,       %rsi
 *                     double *s,              %rdx
 *                     const double *flux,     %rcx
 *                     double dt,              %xmm0
 *                     double dx,              %xmm1
 *                     double c1,              %xmm2
 *                     double c2,              %xmm3
 *                     double c3,              %xmm4
 *                     double smalldens,       %xmm5
 *                     double smalle)          %xmm6
 *
 * Layout: s0/s : 6 doubles per cell (dens, vx, vy, vz, etot, eint)
 *         flux : 5 doubles per face (mass, mx, my, mz, energy), n+1 faces
 */

        .section .rodata
        .align 8
.Lhalf:
        .quad   0x3fe0000000000000      /* 0.5 */

        .text
        .globl  spark_rkupdate
        .type   spark_rkupdate, @function
spark_rkupdate:
        testq   %rdi, %rdi
        jle     .Ldone

        /* fac = c3 * (dt/dx)  -> %xmm7 */
        vdivsd  %xmm1, %xmm0, %xmm7
        vmulsd  %xmm7, %xmm4, %xmm7

        /* end pointer for s0 : %r8 = s0 + 48*n */
        imulq   $48, %rdi, %r8
        addq    %rsi, %r8

        /* live registers in the loop:
         *   %xmm2 = c1, %xmm3 = c2, %xmm5 = smalldens,
         *   %xmm6 = smalle, %xmm7 = fac
         *   scratch: %xmm0, %xmm1, %xmm4, %xmm15
         */
        vmovsd  .Lhalf(%rip), %xmm15

        .align  16
.Lloop:
        vmovsd  (%rsi), %xmm8               /* d0 = s0[6i+0] */
        vmovsd  (%rdx), %xmm9               /* d  = s [6i+0] */

        /* ---------------- mass -> new density ---------------- */
        vmulsd  %xmm2, %xmm8, %xmm0         /* c1 * d0            */
        vmulsd  %xmm3, %xmm9, %xmm1         /* c2 * d             */
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  40(%rcx), %xmm1             /* fluxR[0]           */
        vsubsd  (%rcx), %xmm1, %xmm1        /* fluxR[0]-fluxL[0]  */
        vmulsd  %xmm7, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmaxsd  %xmm5, %xmm0, %xmm10        /* rho = max(mass, smalldens) */

        /* ---------------- x momentum -> vx ---------------- */
        vmovsd  8(%rsi), %xmm0
        vmulsd  %xmm8, %xmm0, %xmm0         /* d0*vx0 */
        vmulsd  %xmm2, %xmm0, %xmm0         /* c1*(d0*vx0) */
        vmovsd  8(%rdx), %xmm1
        vmulsd  %xmm9, %xmm1, %xmm1         /* d*vx */
        vmulsd  %xmm3, %xmm1, %xmm1         /* c2*(d*vx) */
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  48(%rcx), %xmm1
        vsubsd  8(%rcx), %xmm1, %xmm1
        vmulsd  %xmm7, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vdivsd  %xmm10, %xmm0, %xmm11       /* vx */

        /* ---------------- y momentum -> vy ---------------- */
        vmovsd  16(%rsi), %xmm0
        vmulsd  %xmm8, %xmm0, %xmm0
        vmulsd  %xmm2, %xmm0, %xmm0
        vmovsd  16(%rdx), %xmm1
        vmulsd  %xmm9, %xmm1, %xmm1
        vmulsd  %xmm3, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  56(%rcx), %xmm1
        vsubsd  16(%rcx), %xmm1, %xmm1
        vmulsd  %xmm7, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vdivsd  %xmm10, %xmm0, %xmm12       /* vy */

        /* ---------------- z momentum -> vz ---------------- */
        vmovsd  24(%rsi), %xmm0
        vmulsd  %xmm8, %xmm0, %xmm0
        vmulsd  %xmm2, %xmm0, %xmm0
        vmovsd  24(%rdx), %xmm1
        vmulsd  %xmm9, %xmm1, %xmm1
        vmulsd  %xmm3, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  64(%rcx), %xmm1
        vsubsd  24(%rcx), %xmm1, %xmm1
        vmulsd  %xmm7, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vdivsd  %xmm10, %xmm0, %xmm13       /* vz */

        /* ---------------- energy -> etot ---------------- */
        vmovsd  32(%rsi), %xmm0
        vmulsd  %xmm8, %xmm0, %xmm0
        vmulsd  %xmm2, %xmm0, %xmm0
        vmovsd  32(%rdx), %xmm1
        vmulsd  %xmm9, %xmm1, %xmm1
        vmulsd  %xmm3, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  72(%rcx), %xmm1
        vsubsd  32(%rcx), %xmm1, %xmm1
        vmulsd  %xmm7, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vdivsd  %xmm10, %xmm0, %xmm14
        vmaxsd  %xmm6, %xmm14, %xmm14       /* etot = max(E/rho, smalle) */

        /* ---------------- internal energy ---------------- */
        vmulsd  %xmm11, %xmm11, %xmm0       /* vx*vx */
        vmulsd  %xmm12, %xmm12, %xmm1       /* vy*vy */
        vaddsd  %xmm1, %xmm0, %xmm0
        vmulsd  %xmm13, %xmm13, %xmm1       /* vz*vz */
        vaddsd  %xmm1, %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0        /* 0.5*|v|^2 */
        vsubsd  %xmm0, %xmm14, %xmm0
        vmaxsd  %xmm6, %xmm0, %xmm0         /* eint = max(..., smalle) */

        /* ---------------- store ---------------- */
        vmovsd  %xmm10, (%rdx)
        vmovsd  %xmm11, 8(%rdx)
        vmovsd  %xmm12, 16(%rdx)
        vmovsd  %xmm13, 24(%rdx)
        vmovsd  %xmm14, 32(%rdx)
        vmovsd  %xmm0, 40(%rdx)

        addq    $48, %rsi
        addq    $48, %rdx
        addq    $40, %rcx
        cmpq    %r8, %rsi
        jne     .Lloop

.Ldone:
        ret
        .size   spark_rkupdate, .-spark_rkupdate
        .section .note.GNU-stack,"",@progbits
