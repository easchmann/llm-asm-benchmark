/*
 * spark_rkupdate
 *
 * void spark_rkupdate(long n, const double *s0, double *s,
 *                     const double *flux,
 *                     double dt, double dx,
 *                     double c1, double c2, double c3,
 *                     double smalldens, double smalle);
 *
 * x86-64 (System V ABI), GNU assembler, AT&T syntax.
 *
 * State layout (6 consecutive doubles per cell):
 *   0 DENS, 1 VELX, 2 VELY, 3 VELZ, 4 ENER, 5 EINT
 * Flux layout (5 consecutive doubles per face):
 *   0 mass, 1 x-momentum, 2 y-momentum, 3 z-momentum, 4 energy
 *
 * Argument registers:
 *   rdi = n, rsi = s0, rdx = s, rcx = flux
 *   xmm0 = dt, xmm1 = dx
 *   xmm2 = c1, xmm3 = c2, xmm4 = c3
 *   xmm5 = smalldens, xmm6 = smalle
 *
 * Everything is computed in ordinary double precision with SSE2
 * scalar arithmetic; the order of operations follows the C code so
 * the results are bit for bit identical to a non-FMA build of it.
 */

        .text
        .globl  spark_rkupdate
        .type   spark_rkupdate, @function

/*
 * u[v] = c1*u0[v] + c2*us[v] + c3*(-(r*(fr[v]-fl[v])))
 *      = (c1*u0[v] + c2*us[v]) - c3*(r*(fr[v]-fl[v]))
 * leaves the result in %xmm0, uses %xmm1 as scratch.
 * %xmm13 = a[DENS], %xmm14 = b[DENS], %xmm7 = r,
 * %xmm2 = c1, %xmm3 = c2, %xmm4 = c3.
 */
        .macro  ucomp   off
        movsd   \off(%rax), %xmm0         /* a[v]                             */
        mulsd   %xmm13,     %xmm0         /* u0[v] = rho_a * a[v]             */
        mulsd   %xmm2,      %xmm0         /* c1 * u0[v]                       */
        movsd   \off(%r8),  %xmm1         /* b[v]                             */
        mulsd   %xmm14,     %xmm1         /* us[v] = rho_b * b[v]             */
        mulsd   %xmm3,      %xmm1         /* c2 * us[v]                       */
        addsd   %xmm1,      %xmm0         /* c1*u0[v] + c2*us[v]              */
        movsd   \off(%r10), %xmm1         /* fr[v]                            */
        subsd   \off(%r9),  %xmm1         /* fr[v] - fl[v]                    */
        mulsd   %xmm7,      %xmm1         /* r * (fr[v] - fl[v])              */
        mulsd   %xmm4,      %xmm1         /* c3 * (r * (fr[v] - fl[v]))       */
        subsd   %xmm1,      %xmm0         /* u[v]                             */
        .endm

spark_rkupdate:
        testq   %rdi, %rdi
        jle     .Lend

        divsd   %xmm1, %xmm0              /* r = dt / dx                       */
        movapd  %xmm0, %xmm7              /* xmm7 = r                          */
        movsd   .Lhalf(%rip), %xmm15      /* xmm15 = 0.5                       */

        /*
         * persistent pointers (advanced by 48 bytes for the state
         * and 40 bytes for the flux every iteration)
         */
        movq    %rsi, %rax                /* a  = s0 + 6*i                     */
        movq    %rdx, %r8                 /* b  = s  + 6*i                     */
        movq    %rcx, %r9                 /* fl = flux + 5*i                   */
        leaq    40(%rcx), %r10            /* fr = flux + 5*(i+1)               */

.Lloop:
        /* ---------------- u[0] and rho ---------------- */
        movsd   0(%rax), %xmm13           /* rho_a = a[DENS]                   */
        movsd   0(%r8),  %xmm14           /* rho_b = b[DENS]                   */
        movapd  %xmm13,  %xmm8
        mulsd   %xmm2,   %xmm8            /* c1 * rho_a                        */
        movapd  %xmm14,  %xmm1
        mulsd   %xmm3,   %xmm1            /* c2 * rho_b                        */
        addsd   %xmm1,   %xmm8            /* c1*rho_a + c2*rho_b               */
        movsd   0(%r10), %xmm0            /* fr[0]                             */
        subsd   0(%r9),  %xmm0            /* fr[0] - fl[0]                     */
        mulsd   %xmm7,   %xmm0            /* * r                               */
        mulsd   %xmm4,   %xmm0            /* * c3                              */
        subsd   %xmm0,   %xmm8            /* u[0]                              */
        /* rho = u[0] > smalldens ? u[0] : smalldens */
        maxsd   %xmm5,   %xmm8

        /* ---------------- velocities ---------------- */
        ucomp   8
        divsd   %xmm8,  %xmm0             /* vx = u[1] / rho                   */
        movsd   %xmm0,  8(%r8)            /* b[VELX]                           */
        movapd  %xmm0,  %xmm9             /* keep vx                           */

        ucomp   16
        divsd   %xmm8,  %xmm0             /* vy = u[2] / rho                   */
        movsd   %xmm0,  16(%r8)           /* b[VELY]                           */
        movapd  %xmm0,  %xmm10            /* keep vy                           */

        ucomp   24
        divsd   %xmm8,  %xmm0             /* vz = u[3] / rho                   */
        movsd   %xmm0,  24(%r8)           /* b[VELZ]                           */
        movapd  %xmm0,  %xmm11            /* keep vz                           */

        /* ---------------- total energy ---------------- */
        ucomp   32
        divsd   %xmm8,  %xmm0             /* e = u[4] / rho                    */
        /* e = smalle > e ? smalle : e  (max with smalle as first operand) */
        movapd  %xmm6,  %xmm1
        maxsd   %xmm0,  %xmm1
        movsd   %xmm1,  32(%r8)           /* b[ENER]                           */
        movapd  %xmm1,  %xmm12            /* keep e                            */

        /* ---------------- internal energy ---------------- */
        movapd  %xmm9,  %xmm0
        mulsd   %xmm0,  %xmm0             /* vx*vx                             */
        movapd  %xmm10, %xmm1
        mulsd   %xmm1,  %xmm1             /* vy*vy                             */
        addsd   %xmm1,  %xmm0             /* vx*vx + vy*vy                     */
        movapd  %xmm11, %xmm1
        mulsd   %xmm1,  %xmm1             /* vz*vz                             */
        addsd   %xmm1,  %xmm0             /* vx*vx + vy*vy + vz*vz             */
        mulsd   %xmm15, %xmm0             /* 0.5 * (...)                       */
        movapd  %xmm12, %xmm1
        subsd   %xmm0,  %xmm1             /* ei = e - 0.5*(...)                */
        /* b[EINT] = smalle > ei ? smalle : ei */
        movapd  %xmm6,  %xmm0
        maxsd   %xmm1,  %xmm0
        movsd   %xmm0,  40(%r8)           /* b[EINT]                           */

        /* ---------------- next cell ---------------- */
        addq    $48, %rax
        addq    $48, %r8
        addq    $40, %r9
        addq    $40, %r10
        decq    %rdi
        jnz     .Lloop

.Lend:
        ret

        .size   spark_rkupdate, .-spark_rkupdate

        .section .rodata
        .align  8
.Lhalf:
        .double 0.5

        .section .note.GNU-stack,"",@progbits
