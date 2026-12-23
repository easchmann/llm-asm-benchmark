/*
 *  spark_rkupdate -- Runge-Kutta style update of a cell state array.
 *
 *  void spark_rkupdate(long n, const double *s0, double *s,
 *                      const double *flux, double dt, double dx,
 *                      double c1, double c2, double c3,
 *                      double smalldens, double smalle);
 *
 *  System V AMD64 ABI:
 *      %rdi = n, %rsi = s0, %rdx = s, %rcx = flux
 *      %xmm0 = dt, %xmm1 = dx, %xmm2 = c1, %xmm3 = c2, %xmm4 = c3,
 *      %xmm5 = smalldens, %xmm6 = smalle
 *
 *  s0 / s : 6 doubles per cell: rho, vx, vy, vz, E, e   (48 bytes per cell)
 *  flux   : 5 doubles per face: mass, x-mom, y-mom, z-mom, energy
 *           (40 bytes per face)
 *
 *  Per cell i the update is
 *      U0   = (rho0, rho0*vx0, rho0*vy0, rho0*vz0, rho0*E0)
 *      Us   = (rho , rho*vx , rho*vy , rho*vz , rho*E )
 *      W[k] = c1*U0[k] + c2*Us[k] - c3*(dt/dx)*(flux[i+1][k]-flux[i][k])
 *      rho' = max(W[0], smalldens)
 *      v'   = W[1..3]/rho'
 *      E'   = max(W[4]/rho', smalle)
 *      e'   = max(E' - 0.5*(vx'^2+vy'^2+vz'^2), smalle)
 *
 *  The main loop is SSE2 code that processes two cells (two lanes of an
 *  XMM register) at a time.  A single odd cell left over is handled by a
 *  scalar epilogue.  No callee-saved register and no stack slot is used.
 */

        .text
        .globl  spark_rkupdate
        .type   spark_rkupdate, @function
        .p2align 4
spark_rkupdate:
        /* Broadcast every scalar parameter into both lanes of a register.
         * xmm15 = (dt/dx), xmm12 = (c1), xmm13 = (c2), xmm14 = (c3),
         * xmm10 = (smalldens), xmm11 = (smalle)
         */
        divsd   %xmm1, %xmm0            /* dt/dx                                */
        movapd  %xmm0, %xmm15
        unpcklpd %xmm15, %xmm15         /* (dt/dx, dt/dx)                       */
        movapd  %xmm2, %xmm12
        unpcklpd %xmm12, %xmm12         /* (c1, c1)                             */
        movapd  %xmm3, %xmm13
        unpcklpd %xmm13, %xmm13         /* (c2, c2)                             */
        movapd  %xmm4, %xmm14
        unpcklpd %xmm14, %xmm14         /* (c3, c3)                             */
        movapd  %xmm5, %xmm10
        unpcklpd %xmm10, %xmm10         /* (smalldens, smalldens)               */
        movapd  %xmm6, %xmm11
        unpcklpd %xmm11, %xmm11         /* (smalle, smalle)                     */

        cmpq    $2, %rdi
        jl      .Ltail

        .p2align 4
.Lpair:
        /* ------------ component 0 : density -> rho' in xmm4 ------------    */
        movsd   0(%rsi), %xmm0          /* (rho0_a, rho0_b)                     */
        movhpd  48(%rsi), %xmm0
        movsd   0(%rdx), %xmm1          /* (rho_a , rho_b )                     */
        movhpd  48(%rdx), %xmm1
        movsd   0(%rcx), %xmm2          /* (flux[i][0], flux[i+1][0])           */
        movhpd  40(%rcx), %xmm2
        movsd   40(%rcx), %xmm3         /* (flux[i+1][0], flux[i+2][0])         */
        movhpd  80(%rcx), %xmm3
        subpd   %xmm2, %xmm3            /* flux difference                      */
        mulpd   %xmm15, %xmm3           /* * (dt/dx)                            */
        mulpd   %xmm14, %xmm3           /* * c3                                 */
        movapd  %xmm0, %xmm4
        mulpd   %xmm12, %xmm4           /* c1 * U0[0]                           */
        movapd  %xmm1, %xmm2
        mulpd   %xmm13, %xmm2           /* c2 * Us[0]                           */
        addpd   %xmm2, %xmm4
        subpd   %xmm3, %xmm4            /* W[0]                                 */
        maxpd   %xmm10, %xmm4           /* rho'                                 */

        /* ------------ component 1 : x-velocity -> xmm5 ------------------    */
        movsd   8(%rsi), %xmm5
        movhpd  56(%rsi), %xmm5
        movsd   8(%rdx), %xmm3
        movhpd  56(%rdx), %xmm3
        movsd   8(%rcx), %xmm6
        movhpd  48(%rcx), %xmm6
        movsd   48(%rcx), %xmm7
        movhpd  88(%rcx), %xmm7
        subpd   %xmm6, %xmm7
        mulpd   %xmm15, %xmm7
        mulpd   %xmm14, %xmm7
        mulpd   %xmm0, %xmm5           /* rho0 * vx0                           */
        mulpd   %xmm1, %xmm3           /* rho  * vx                            */
        mulpd   %xmm12, %xmm5
        mulpd   %xmm13, %xmm3
        addpd   %xmm3, %xmm5
        subpd   %xmm7, %xmm5           /* W[1]                                 */
        divpd   %xmm4, %xmm5           /* vx'                                  */

        /* ------------ component 2 : y-velocity -> xmm8 ------------------    */
        movsd   16(%rsi), %xmm8
        movhpd  64(%rsi), %xmm8
        movsd   16(%rdx), %xmm3
        movhpd  64(%rdx), %xmm3
        movsd   16(%rcx), %xmm6
        movhpd  56(%rcx), %xmm6
        movsd   56(%rcx), %xmm7
        movhpd  96(%rcx), %xmm7
        subpd   %xmm6, %xmm7
        mulpd   %xmm15, %xmm7
        mulpd   %xmm14, %xmm7
        mulpd   %xmm0, %xmm8
        mulpd   %xmm1, %xmm3
        mulpd   %xmm12, %xmm8
        mulpd   %xmm13, %xmm3
        addpd   %xmm3, %xmm8
        subpd   %xmm7, %xmm8
        divpd   %xmm4, %xmm8           /* vy'                                  */

        /* ------------ component 3 : z-velocity -> xmm9 ------------------    */
        movsd   24(%rsi), %xmm9
        movhpd  72(%rsi), %xmm9
        movsd   24(%rdx), %xmm3
        movhpd  72(%rdx), %xmm3
        movsd   24(%rcx), %xmm6
        movhpd  64(%rcx), %xmm6
        movsd   64(%rcx), %xmm7
        movhpd  104(%rcx), %xmm7
        subpd   %xmm6, %xmm7
        mulpd   %xmm15, %xmm7
        mulpd   %xmm14, %xmm7
        mulpd   %xmm0, %xmm9
        mulpd   %xmm1, %xmm3
        mulpd   %xmm12, %xmm9
        mulpd   %xmm13, %xmm3
        addpd   %xmm3, %xmm9
        subpd   %xmm7, %xmm9
        divpd   %xmm4, %xmm9           /* vz'                                  */

        /* ------------ component 4 : total energy -> xmm2 ----------------    */
        movsd   32(%rsi), %xmm2
        movhpd  80(%rsi), %xmm2
        movsd   32(%rdx), %xmm3
        movhpd  80(%rdx), %xmm3
        movsd   32(%rcx), %xmm6
        movhpd  72(%rcx), %xmm6
        movsd   72(%rcx), %xmm7
        movhpd  112(%rcx), %xmm7
        subpd   %xmm6, %xmm7
        mulpd   %xmm15, %xmm7
        mulpd   %xmm14, %xmm7
        mulpd   %xmm0, %xmm2
        mulpd   %xmm1, %xmm3
        mulpd   %xmm12, %xmm2
        mulpd   %xmm13, %xmm3
        addpd   %xmm3, %xmm2
        subpd   %xmm7, %xmm2
        divpd   %xmm4, %xmm2
        maxpd   %xmm11, %xmm2          /* E'                                  */

        /* ------------ internal energy -> xmm3 ---------------------------    */
        movapd  %xmm5, %xmm0            /* RHO0 no longer needed                */
        mulpd   %xmm5, %xmm0            /* vx'^2                                */
        movapd  %xmm8, %xmm1
        mulpd   %xmm8, %xmm1            /* vy'^2                                */
        addpd   %xmm1, %xmm0
        movapd  %xmm9, %xmm3
        mulpd   %xmm9, %xmm3            /* vz'^2                                */
        addpd   %xmm3, %xmm0            /* vx'^2 + vy'^2 + vz'^2                */
        movsd   .Lhalf(%rip), %xmm6
        unpcklpd %xmm6, %xmm6
        mulpd   %xmm6, %xmm0            /* 0.5 * (sum of squares)               */
        movapd  %xmm2, %xmm3
        subpd   %xmm0, %xmm3            /* E' - 0.5*sum                         */
        maxpd   %xmm11, %xmm3           /* e'                                   */

        /* ------------ store both cells ----------------------------------    */
        movsd   %xmm4, 0(%rdx)          /* rho'                                 */
        movhpd  %xmm4, 48(%rdx)
        movsd   %xmm5, 8(%rdx)          /* vx'                                  */
        movhpd  %xmm5, 56(%rdx)
        movsd   %xmm8, 16(%rdx)         /* vy'                                  */
        movhpd  %xmm8, 64(%rdx)
        movsd   %xmm9, 24(%rdx)         /* vz'                                  */
        movhpd  %xmm9, 72(%rdx)
        movsd   %xmm2, 32(%rdx)         /* E'                                   */
        movhpd  %xmm2, 80(%rdx)
        movsd   %xmm3, 40(%rdx)         /* e'                                   */
        movhpd  %xmm3, 88(%rdx)

        addq    $96, %rsi               /* 2 cells * 48 bytes                   */
        addq    $96, %rdx
        addq    $80, %rcx               /* 2 faces  * 40 bytes                  */
        subq    $2, %rdi
        cmpq    $2, %rdi
        jge     .Lpair

        /* =====================================================================
         * Scalar epilogue for the single remaining cell (odd n).
         */
.Ltail:
        cmpq    $1, %rdi
        jne     .Ldone

        /* ---- k = 0 : density -> rho' kept in xmm4 ---- */
        movsd   0(%rsi), %xmm0          /* rho0                                 */
        movsd   0(%rdx), %xmm1          /* rho                                  */
        movsd   0(%rcx), %xmm5          /* flux[i][0]                           */
        movsd   40(%rcx), %xmm6         /* flux[i+1][0]                         */
        subsd   %xmm5, %xmm6
        mulsd   %xmm15, %xmm6
        mulsd   %xmm14, %xmm6
        movapd  %xmm0, %xmm2
        mulsd   %xmm12, %xmm2           /* c1 * rho0                            */
        movapd  %xmm1, %xmm3
        mulsd   %xmm13, %xmm3           /* c2 * rho                             */
        addsd   %xmm3, %xmm2
        subsd   %xmm6, %xmm2            /* W[0]                                 */
        maxsd   %xmm10, %xmm2           /* rho'                                 */
        movapd  %xmm2, %xmm4

        /* ---- k = 1 : x-velocity -> xmm2 ---- */
        movsd   8(%rsi), %xmm2
        movsd   8(%rdx), %xmm3
        movsd   8(%rcx), %xmm5
        movsd   48(%rcx), %xmm6
        subsd   %xmm5, %xmm6
        mulsd   %xmm15, %xmm6
        mulsd   %xmm14, %xmm6
        mulsd   %xmm0, %xmm2            /* rho0 * vx0                           */
        mulsd   %xmm1, %xmm3            /* rho  * vx                            */
        mulsd   %xmm12, %xmm2
        mulsd   %xmm13, %xmm3
        addsd   %xmm3, %xmm2
        subsd   %xmm6, %xmm2
        divsd   %xmm4, %xmm2            /* vx'                                  */

        /* ---- k = 2 : y-velocity -> xmm3 ---- */
        movsd   16(%rsi), %xmm3
        movsd   16(%rdx), %xmm6
        movsd   16(%rcx), %xmm7
        movsd   56(%rcx), %xmm8
        subsd   %xmm7, %xmm8
        mulsd   %xmm15, %xmm8
        mulsd   %xmm14, %xmm8
        mulsd   %xmm0, %xmm3
        mulsd   %xmm1, %xmm6
        mulsd   %xmm12, %xmm3
        mulsd   %xmm13, %xmm6
        addsd   %xmm6, %xmm3
        subsd   %xmm8, %xmm3
        divsd   %xmm4, %xmm3            /* vy'                                  */

        /* ---- k = 3 : z-velocity -> xmm5 ---- */
        movsd   24(%rsi), %xmm5
        movsd   24(%rdx), %xmm6
        movsd   24(%rcx), %xmm7
        movsd   64(%rcx), %xmm8
        subsd   %xmm7, %xmm8
        mulsd   %xmm15, %xmm8
        mulsd   %xmm14, %xmm8
        mulsd   %xmm0, %xmm5
        mulsd   %xmm1, %xmm6
        mulsd   %xmm12, %xmm5
        mulsd   %xmm13, %xmm6
        addsd   %xmm6, %xmm5
        subsd   %xmm8, %xmm5
        divsd   %xmm4, %xmm5            /* vz'                                  */

        /* ---- k = 4 : total energy -> xmm6 = E' ---- */
        movsd   32(%rsi), %xmm6
        movsd   32(%rdx), %xmm7
        movsd   32(%rcx), %xmm8
        movsd   72(%rcx), %xmm9
        subsd   %xmm8, %xmm9
        mulsd   %xmm15, %xmm9
        mulsd   %xmm14, %xmm9
        mulsd   %xmm0, %xmm6
        mulsd   %xmm1, %xmm7
        mulsd   %xmm12, %xmm6
        mulsd   %xmm13, %xmm7
        addsd   %xmm7, %xmm6
        subsd   %xmm9, %xmm6
        divsd   %xmm4, %xmm6
        maxsd   %xmm11, %xmm6           /* E'                                   */

        /* ---- internal energy -> xmm7 ---- */
        movapd  %xmm2, %xmm0
        mulsd   %xmm2, %xmm0            /* vx'^2                                */
        movapd  %xmm3, %xmm1
        mulsd   %xmm3, %xmm1            /* vy'^2                                */
        addsd   %xmm1, %xmm0
        movapd  %xmm5, %xmm1
        mulsd   %xmm5, %xmm1            /* vz'^2                                */
        addsd   %xmm1, %xmm0
        mulsd   .Lhalf(%rip), %xmm0     /* 0.5 * (sum of squares)               */
        movapd  %xmm6, %xmm7
        subsd   %xmm0, %xmm7            /* E' - 0.5*sum                         */
        maxsd   %xmm11, %xmm7           /* e'                                   */

        /* ---- store the cell ---- */
        movsd   %xmm4, 0(%rdx)          /* rho'                                 */
        movsd   %xmm2, 8(%rdx)          /* vx'                                  */
        movsd   %xmm3, 16(%rdx)         /* vy'                                  */
        movsd   %xmm5, 24(%rdx)         /* vz'                                  */
        movsd   %xmm6, 32(%rdx)         /* E'                                   */
        movsd   %xmm7, 40(%rdx)         /* e'                                   */

.Ldone:
        ret
        .size   spark_rkupdate, .-spark_rkupdate

        .section .rodata
        .p2align 3
.Lhalf: .double 0.5

        .section .note.GNU-stack,"",@progbits
