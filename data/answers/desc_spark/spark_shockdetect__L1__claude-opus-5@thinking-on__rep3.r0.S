/* spark_shockdetect: shock detection on x-direction primitive state
 *
 *   void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *
 *   rdi = n, rsi = q, xmm0 = tiny, rdx = shock
 *
 * Cell layout: cell i (i = -1 .. n) begins at q + 56*(i+1)
 *   +0  density
 *   +8  x-velocity
 *   +16 y-velocity
 *   +24 z-velocity
 *   +32 pressure
 *   +40 gamma
 *   +48 internal energy
 */

        .text
        .globl  spark_shockdetect
        .type   spark_shockdetect,@function
spark_shockdetect:
        testq   %rdi, %rdi
        jle     .Ldone

        vmovapd %xmm0, %xmm15               /* tiny                          */
        vmovsd  .Lhalf(%rip), %xmm13        /* 0.5                           */
        vmovsd  .Lmtenth(%rip), %xmm14      /* -0.1                          */

/* ---- cell -1 : pm = xmm1, cm = xmm2, um = xmm3 --------------------------- */
        vmovsd  32(%rsi), %xmm1             /* p[-1]                         */
        vmovsd  8(%rsi), %xmm3              /* u[-1]                         */
        vmovsd  40(%rsi), %xmm2             /* gamma[-1]                     */
        vmulsd  32(%rsi), %xmm2, %xmm2      /* gamma*p                       */
        vmovsd  (%rsi), %xmm10              /* rho[-1]                       */
        vmaxsd  %xmm15, %xmm10, %xmm10      /* max(rho,tiny)                 */
        vdivsd  %xmm10, %xmm2, %xmm2
        vsqrtsd %xmm2, %xmm2, %xmm2         /* c[-1]                         */

/* ---- cell 0 : p0 = xmm4, c0 = xmm5, u0 = xmm6 --------------------------- */
        vmovsd  88(%rsi), %xmm4             /* p[0]                          */
        vmovsd  64(%rsi), %xmm6             /* u[0]                          */
        vmovsd  96(%rsi), %xmm5             /* gamma[0]                      */
        vmulsd  88(%rsi), %xmm5, %xmm5
        vmovsd  56(%rsi), %xmm10            /* rho[0]                        */
        vmaxsd  %xmm15, %xmm10, %xmm10
        vdivsd  %xmm10, %xmm5, %xmm5
        vsqrtsd %xmm5, %xmm5, %xmm5         /* c[0]                          */

        leaq    112(%rsi), %rax             /* -> cell 1                     */
        xorl    %ecx, %ecx                  /* i = 0                         */

        .p2align 4
.Lloop:
/* ---- cell i+1 : pp = xmm7, cp = xmm8, up = xmm9 ------------------------- */
        vmovsd  32(%rax), %xmm7             /* p[i+1]                        */
        vmovsd  8(%rax), %xmm9              /* u[i+1]                        */
        vmovsd  40(%rax), %xmm8             /* gamma[i+1]                    */
        vmulsd  %xmm7, %xmm8, %xmm8         /* gamma*p                       */
        vmovsd  (%rax), %xmm10              /* rho[i+1]                      */
        vmaxsd  %xmm15, %xmm10, %xmm10
        vdivsd  %xmm10, %xmm8, %xmm8
        vsqrtsd %xmm8, %xmm8, %xmm8         /* c[i+1]                        */

/* ---- pmin, cmin -------------------------------------------------------- */
        vminsd  %xmm4, %xmm1, %xmm10        /* min(p[i-1], p[i])             */
        vminsd  %xmm7, %xmm10, %xmm10       /* pmin                          */
        vminsd  %xmm5, %xmm2, %xmm11        /* min(c[i-1], c[i])             */
        vminsd  %xmm8, %xmm11, %xmm11       /* cmin                          */

/* ---- div = 0.5*(u[i+1] - u[i-1]) --------------------------------------- */
        vsubsd  %xmm3, %xmm9, %xmm12
        vmulsd  %xmm13, %xmm12, %xmm12      /* div                           */

/* ---- grad = |0.5*(p[i+1] - p[i-1])| ------------------------------------ */
        vsubsd  %xmm1, %xmm7, %xmm0
        vmulsd  %xmm13, %xmm0, %xmm0
        vandpd  .Labs(%rip), %xmm0, %xmm0   /* grad                          */

/* ---- thresholds -------------------------------------------------------- */
        vmulsd  %xmm13, %xmm10, %xmm10      /* 0.5*pmin                      */
        vmulsd  %xmm14, %xmm11, %xmm11      /* -(0.1*cmin)                   */

        vcomisd %xmm10, %xmm0               /* grad >= 0.5*pmin ?            */
        setae   %r8b
        vcomisd %xmm12, %xmm11              /* -(0.1*cmin) >= div ?          */
        setae   %r9b
        andb    %r9b, %r8b
        movzbq  %r8b, %r8
        movq    %r8, (%rdx,%rcx,8)

/* ---- slide the window one cell to the right ---------------------------- */
        vmovapd %xmm4, %xmm1
        vmovapd %xmm5, %xmm2
        vmovapd %xmm6, %xmm3
        vmovapd %xmm7, %xmm4
        vmovapd %xmm8, %xmm5
        vmovapd %xmm9, %xmm6

        addq    $56, %rax
        incq    %rcx
        cmpq    %rdi, %rcx
        jl      .Lloop

.Ldone:
        ret
        .size   spark_shockdetect,.-spark_shockdetect

        .section .rodata
        .p2align 4
.Labs:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
.Lhalf:
        .double 0.5
.Lmtenth:
        .double -0.1
        .section .note.GNU-stack,"",@progbits
