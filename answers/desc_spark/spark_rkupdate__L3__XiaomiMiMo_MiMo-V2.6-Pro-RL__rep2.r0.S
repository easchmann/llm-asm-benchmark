/*
 * void spark_rkupdate(long n, const double *s0, double *s,
 *                     const double *flux,
 *                     double dt, double dx, double c1, double c2, double c3,
 *                     double smalldens, double smalle);
 *
 * x86-64, SysV ABI, GNU assembler (AT&T syntax), SSE2 only.
 */

        .text
        .p2align 4
        .globl  spark_rkupdate
        .type   spark_rkupdate, @function
spark_rkupdate:
        /*
         * Arguments (SysV AMD64):
         *   rdi = n
         *   rsi = s0
         *   rdx = s
         *   rcx = flux
         *   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3
         *   xmm5 = smalldens, xmm6 = smalle
         */

        /* ratio = c3 * (dt / dx) */
        divsd   %xmm1, %xmm0            /* dt / dx                     */
        mulsd   %xmm4, %xmm0            /* c3 * (dt / dx)              */

        /* constants kept in registers for the whole loop */
        movapd  %xmm2, %xmm8            /* c1                          */
        movapd  %xmm3, %xmm9            /* c2                          */
        movapd  %xmm0, %xmm10           /* ratio                       */
        movapd  %xmm5, %xmm11           /* smalldens                   */
        movapd  %xmm6, %xmm12           /* smalle                      */
        movsd   .Lhalf(%rip), %xmm13    /* 0.5                         */

        testq   %rdi, %rdi
        jle     .Ldone

        movq    %rsi, %r8               /* s0 walker                   */
        movq    %rdx, %r9               /* s walker                    */
        movq    %rcx, %r10              /* flux walker (face i base)   */

        .p2align 4
.Lloop:
        /*
         *   a0 = c1 * s0.rho
         *   a1 = c2 * s.rho
         *   conserved = a0 * (1, u0, v0, w0, e0)
         *             + a1 * (1, u , v , w , e )
         */
        movsd   0(%r8), %xmm5           /* rho0                        */
        movsd   0(%r9), %xmm6           /* rho                         */
        mulsd   %xmm8, %xmm5            /* a0 = c1 * rho0              */
        mulsd   %xmm9, %xmm6            /* a1 = c2 * rho               */

        /* mass */
        movapd  %xmm5, %xmm0
        addsd   %xmm6, %xmm0            /* c1*rho0 + c2*rho            */

        /* x momentum */
        movsd   8(%r8), %xmm7           /* u0                          */
        mulsd   %xmm5, %xmm7            /* a0 * u0                     */
        movsd   8(%r9), %xmm1           /* u                           */
        mulsd   %xmm6, %xmm1            /* a1 * u                      */
        addsd   %xmm7, %xmm1

        /* y momentum */
        movsd   16(%r8), %xmm7          /* v0                          */
        mulsd   %xmm5, %xmm7
        movsd   16(%r9), %xmm2          /* v                           */
        mulsd   %xmm6, %xmm2
        addsd   %xmm7, %xmm2

        /* z momentum */
        movsd   24(%r8), %xmm7          /* w0                          */
        mulsd   %xmm5, %xmm7
        movsd   24(%r9), %xmm3          /* w                           */
        mulsd   %xmm6, %xmm3
        addsd   %xmm7, %xmm3

        /* total energy (density times energy per mass) */
        movsd   32(%r8), %xmm7          /* e0                          */
        mulsd   %xmm5, %xmm7
        movsd   32(%r9), %xmm4          /* e                           */
        mulsd   %xmm6, %xmm4
        addsd   %xmm7, %xmm4

        /*
         * -= ratio * (flux[right] - flux[left])  for the five components
         *    xmm0 = mass, xmm1 = x-mom, xmm2 = y-mom, xmm3 = z-mom, xmm4 = energy
         */
        movsd   0(%r10), %xmm5
        movsd   40(%r10), %xmm7
        subsd   %xmm5, %xmm7
        mulsd   %xmm10, %xmm7
        subsd   %xmm7, %xmm0

        movsd   8(%r10), %xmm5
        movsd   48(%r10), %xmm7
        subsd   %xmm5, %xmm7
        mulsd   %xmm10, %xmm7
        subsd   %xmm7, %xmm1

        movsd   16(%r10), %xmm5
        movsd   56(%r10), %xmm7
        subsd   %xmm5, %xmm7
        mulsd   %xmm10, %xmm7
        subsd   %xmm7, %xmm2

        movsd   24(%r10), %xmm5
        movsd   64(%r10), %xmm7
        subsd   %xmm5, %xmm7
        mulsd   %xmm10, %xmm7
        subsd   %xmm7, %xmm3

        movsd   32(%r10), %xmm5
        movsd   72(%r10), %xmm7
        subsd   %xmm5, %xmm7
        mulsd   %xmm10, %xmm7
        subsd   %xmm7, %xmm4

        /* new density = max(mass, smalldens) */
        maxsd   %xmm11, %xmm0           /* xmm0 = new rho              */

        /*
         * velocities / energy per mass: divide by the new density
         *   xmm6 = (mx, my) -> (ux, uy)
         *   xmm7 = (mz, me) -> (uz, etot)
         */
        movapd  %xmm1, %xmm6
        unpcklpd %xmm2, %xmm6
        movapd  %xmm3, %xmm7
        unpcklpd %xmm4, %xmm7
        movapd  %xmm0, %xmm5
        unpcklpd %xmm0, %xmm5           /* (rho, rho)                  */
        divpd   %xmm5, %xmm6
        divpd   %xmm5, %xmm7

        /* store density, ux, uy, uz */
        movsd   %xmm0, 0(%r9)
        movupd  %xmm6, 8(%r9)           /* ux, uy                      */
        movsd   %xmm7, 24(%r9)          /* uz                          */

        /* total energy per mass, at least smalle */
        movhlps %xmm7, %xmm1            /* xmm1 = etot                 */
        maxsd   %xmm12, %xmm1
        movsd   %xmm1, 32(%r9)

        /* kinetic energy 0.5*(ux^2+uy^2+uz^2) */
        mulpd   %xmm6, %xmm6            /* (ux^2, uy^2)                */
        movapd  %xmm6, %xmm2
        movhlps %xmm6, %xmm2            /* xmm2 = uy^2                 */
        addsd   %xmm6, %xmm2            /* ux^2 + uy^2                 */
        mulsd   %xmm7, %xmm7            /* uz^2                        */
        addsd   %xmm7, %xmm2
        mulsd   %xmm13, %xmm2           /* * 0.5                       */

        /* internal energy = etot - kinetic, at least smalle */
        subsd   %xmm2, %xmm1
        maxsd   %xmm12, %xmm1
        movsd   %xmm1, 40(%r9)

        /* advance: s0 and s by 6 doubles, flux by 5 doubles */
        addq    $48, %r8
        addq    $48, %r9
        addq    $40, %r10
        decq    %rdi
        jnz     .Lloop

.Ldone:
        ret

        .section .rodata
        .p2align 3
.Lhalf:
        .double 0.5

        .section .note.GNU-stack,"",@progbits
