/* ------------------------------------------------------------------
 * spark_rkupdate
 *
 * void spark_rkupdate(long n, const double *s0, double *s,
 *                     const double *flux,
 *                     double dt, double dx,
 *                     double c1, double c2, double c3,
 *                     double smalldens, double smalle);
 *
 * x86-64 System V ABI, GNU as (AT&T syntax), AVX / SSE2 code only.
 *
 * Register assignment inside the loop:
 *   rdi  = remaining cell count
 *   rsi  = &s0[i]     (stride 48 = 6 doubles)
 *   rdx  = &s[i]      (stride 48)
 *   rcx  = &flux[face i]  (stride 40 = 5 doubles)
 *   xmm0 = rho0 / scratch
 *   xmm1 = dt/dx
 *   xmm2 = c1, xmm3 = c2, xmm4 = c3
 *   xmm5 = smalldens, xmm6 = smalle, xmm15 = 0.5
 *   xmm7 = rho, xmm13 = rho'
 *   xmm8/xmm9/xmm10 = scratch, xmm11 = kinetic accumulator
 *
 * The evaluation order reproduces exactly
 *   W[k] = c1*U0[k] + c2*Us[k] + c3 * (-(dt/dx) * (flux[i+1][k]-flux[i][k]))
 * ------------------------------------------------------------------ */

        .text
        .p2align 4
        .globl  spark_rkupdate
        .type   spark_rkupdate, @function
spark_rkupdate:
        /* rdi=n, rsi=s0, rdx=s, rcx=flux,
           xmm0=dt, xmm1=dx, xmm2=c1, xmm3=c2, xmm4=c3,
           xmm5=smalldens, xmm6=smalle */
        test    %rdi, %rdi
        jle     .Lexit

        vdivsd  %xmm1, %xmm0, %xmm1          /* xmm1 = dt/dx              */
        vmovsd  .Lhalf(%rip), %xmm15         /* xmm15 = 0.5               */
        /* xmm2 = c1, xmm3 = c2, xmm4 = c3, xmm5 = smalldens, xmm6 = smalle */

        .p2align 4
.Lloop:
        vmovsd  0(%rsi), %xmm0               /* rho0                      */
        vmovsd  0(%rdx), %xmm7               /* rho                       */

        /* ---------- k = 0 : mass ---------- */
        vmulsd  %xmm2, %xmm0, %xmm8          /* c1*U0[0] = c1*rho0        */
        vmulsd  %xmm3, %xmm7, %xmm9          /* c2*Us[0] = c2*rho         */
        vaddsd  %xmm9, %xmm8, %xmm8
        vmovsd  40(%rcx), %xmm10             /* flux[i+1][0]              */
        vsubsd  0(%rcx), %xmm10, %xmm10      /* - (flux[i][0])            */
        vmulsd  %xmm1, %xmm10, %xmm10        /* (dt/dx)*(df)              */
        vmulsd  %xmm4, %xmm10, %xmm10        /* c3 * (...)                */
        vsubsd  %xmm10, %xmm8, %xmm8         /* W[0]                      */
        vmaxsd  %xmm5, %xmm8, %xmm13         /* rho' = max(W[0],smalldens)*/
        vmovsd  %xmm13, 0(%rdx)              /* s[i].density              */
        vxorpd  %xmm11, %xmm11, %xmm11       /* v'^2 accumulation         */

        /* ---------- k = 1 : x momentum ---------- */
        vmulsd  8(%rsi), %xmm0, %xmm8        /* rho0*vx0                  */
        vmulsd  8(%rdx), %xmm7, %xmm9        /* rho*vx                    */
        vmulsd  %xmm2, %xmm8, %xmm8
        vmulsd  %xmm3, %xmm9, %xmm9
        vaddsd  %xmm9, %xmm8, %xmm8
        vmovsd  48(%rcx), %xmm10
        vsubsd  8(%rcx), %xmm10, %xmm10
        vmulsd  %xmm1, %xmm10, %xmm10
        vmulsd  %xmm4, %xmm10, %xmm10
        vsubsd  %xmm10, %xmm8, %xmm8         /* W[1]                      */
        vdivsd  %xmm13, %xmm8, %xmm8         /* vx' = W[1]/rho'           */
        vmovsd  %xmm8, 8(%rdx)               /* s[i].xvel                 */
        vmulsd  %xmm8, %xmm8, %xmm10
        vaddsd  %xmm10, %xmm11, %xmm11

        /* ---------- k = 2 : y momentum ---------- */
        vmulsd  16(%rsi), %xmm0, %xmm8
        vmulsd  16(%rdx), %xmm7, %xmm9
        vmulsd  %xmm2, %xmm8, %xmm8
        vmulsd  %xmm3, %xmm9, %xmm9
        vaddsd  %xmm9, %xmm8, %xmm8
        vmovsd  56(%rcx), %xmm10
        vsubsd  16(%rcx), %xmm10, %xmm10
        vmulsd  %xmm1, %xmm10, %xmm10
        vmulsd  %xmm4, %xmm10, %xmm10
        vsubsd  %xmm10, %xmm8, %xmm8         /* W[2]                      */
        vdivsd  %xmm13, %xmm8, %xmm8         /* vy' = W[2]/rho'           */
        vmovsd  %xmm8, 16(%rdx)              /* s[i].yvel                 */
        vmulsd  %xmm8, %xmm8, %xmm10
        vaddsd  %xmm10, %xmm11, %xmm11

        /* ---------- k = 3 : z momentum ---------- */
        vmulsd  24(%rsi), %xmm0, %xmm8
        vmulsd  24(%rdx), %xmm7, %xmm9
        vmulsd  %xmm2, %xmm8, %xmm8
        vmulsd  %xmm3, %xmm9, %xmm9
        vaddsd  %xmm9, %xmm8, %xmm8
        vmovsd  64(%rcx), %xmm10
        vsubsd  24(%rcx), %xmm10, %xmm10
        vmulsd  %xmm1, %xmm10, %xmm10
        vmulsd  %xmm4, %xmm10, %xmm10
        vsubsd  %xmm10, %xmm8, %xmm8         /* W[3]                      */
        vdivsd  %xmm13, %xmm8, %xmm8         /* vz' = W[3]/rho'           */
        vmovsd  %xmm8, 24(%rdx)              /* s[i].zvel                 */
        vmulsd  %xmm8, %xmm8, %xmm10
        vaddsd  %xmm10, %xmm11, %xmm11

        /* ---------- k = 4 : total energy ---------- */
        vmulsd  32(%rsi), %xmm0, %xmm8       /* rho0*E0                   */
        vmulsd  32(%rdx), %xmm7, %xmm9       /* rho*E                     */
        vmulsd  %xmm2, %xmm8, %xmm8
        vmulsd  %xmm3, %xmm9, %xmm9
        vaddsd  %xmm9, %xmm8, %xmm8
        vmovsd  72(%rcx), %xmm10
        vsubsd  32(%rcx), %xmm10, %xmm10
        vmulsd  %xmm1, %xmm10, %xmm10
        vmulsd  %xmm4, %xmm10, %xmm10
        vsubsd  %xmm10, %xmm8, %xmm8         /* W[4]                      */
        vdivsd  %xmm13, %xmm8, %xmm8         /* W[4]/rho'                 */
        vmaxsd  %xmm6, %xmm8, %xmm8          /* E' = max(., smalle)       */
        vmovsd  %xmm8, 32(%rdx)              /* s[i].E                    */

        /* ---------- internal energy ---------- */
        vmulsd  %xmm15, %xmm11, %xmm11       /* 0.5*(vx'^2+vy'^2+vz'^2)   */
        vsubsd  %xmm11, %xmm8, %xmm8         /* E' - 0.5*...              */
        vmaxsd  %xmm6, %xmm8, %xmm8          /* e' = max(., smalle)       */
        vmovsd  %xmm8, 40(%rdx)              /* s[i].e                    */

        /* ---------- next cell ---------- */
        addq    $48, %rsi                    /* s0  += 6                  */
        addq    $48, %rdx                    /* s   += 6                  */
        addq    $40, %rcx                    /* flux face += 5            */
        decq    %rdi
        jnz     .Lloop

.Lexit:
        ret
        .size   spark_rkupdate, .-spark_rkupdate

        .section .rodata
        .p2align 3
.Lhalf:
        .double 0.5

        .section .note.GNU-stack,"",@progbits
