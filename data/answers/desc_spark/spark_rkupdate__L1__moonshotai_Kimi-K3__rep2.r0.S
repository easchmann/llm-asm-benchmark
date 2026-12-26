/* spark_rkupdate: Runge-Kutta conservative update for 1D Euler state.
 *
 * void spark_rkupdate(long n, const double *s0, double *s,
 *                     const double *flux, double dt, double dx,
 *                     double c1, double c2, double c3,
 *                     double smalldens, double smalle)
 *
 * System V AMD64:
 *   rdi = n, rsi = s0, rdx = s, rcx = flux
 *   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2,
 *   xmm4 = c3, xmm5 = smalldens, xmm6 = smalle
 *
 * All arithmetic is done with scalar SSE2 double-precision ops in the
 * same order as the C expression (no FMA), so results are bit-exact
 * with respect to a straightforward IEEE evaluation.
 */

    .text
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function
spark_rkupdate:
    /* ---- hoist loop-invariant constants ---- */
    movapd  %xmm2,  %xmm8           /* xmm8  = c1                 */
    movapd  %xmm3,  %xmm9           /* xmm9  = c2                 */
    movapd  %xmm4,  %xmm10          /* xmm10 = c3                 */
    movapd  %xmm5,  %xmm12          /* xmm12 = smalldens          */
    movapd  %xmm6,  %xmm13          /* xmm13 = smalle             */
    movapd  %xmm0,  %xmm11
    divsd   %xmm1,  %xmm11          /* xmm11 = dt/dx              */
    movsd   .Lnegmask(%rip), %xmm15
    xorpd   %xmm15, %xmm11          /* xmm11 = -(dt/dx)           */
    movsd   .Lhalf(%rip), %xmm14    /* xmm14 = 0.5                */

    testq   %rdi, %rdi
    jle     .Ldone
    movq    %rdi, %r8               /* cell counter               */

    .p2align 4
.Lcell:
    /* ----------- W[0] = c1*rho0 + c2*rho + c3*(X*(fR0-fL0)) ------- */
    movsd   (%rsi), %xmm0           /* rho0                        */
    mulsd   %xmm8,  %xmm0           /* c1*U0[0]                    */
    movsd   (%rdx), %xmm5           /* rho                         */
    mulsd   %xmm9,  %xmm5           /* c2*Us[0]                    */
    addsd   %xmm5,  %xmm0
    movsd   40(%rcx), %xmm5         /* flux[i+1][0]                */
    subsd   (%rcx), %xmm5           /* diff                        */
    mulsd   %xmm11, %xmm5           /* -(dt/dx)*diff               */
    mulsd   %xmm10, %xmm5           /* c3*(...)                    */
    addsd   %xmm5,  %xmm0           /* W[0]                        */

    /* ----------- W[1] (x-momentum) ----------- */
    movsd   (%rsi), %xmm5
    mulsd   8(%rsi), %xmm5          /* U0[1] = rho0*vx0            */
    mulsd   %xmm8,  %xmm5           /* c1*U0[1]                    */
    movsd   (%rdx), %xmm6
    mulsd   8(%rdx), %xmm6          /* Us[1] = rho*vx              */
    mulsd   %xmm9,  %xmm6           /* c2*Us[1]                    */
    addsd   %xmm6,  %xmm5
    movsd   48(%rcx), %xmm6         /* flux[i+1][1]                */
    subsd   8(%rcx), %xmm6
    mulsd   %xmm11, %xmm6
    mulsd   %xmm10, %xmm6
    addsd   %xmm6,  %xmm5
    movsd   %xmm5,  %xmm1           /* W[1]                        */

    /* ----------- W[2] (y-momentum) ----------- */
    movsd   (%rsi), %xmm5
    mulsd   16(%rsi), %xmm5
    mulsd   %xmm8,  %xmm5
    movsd   (%rdx), %xmm6
    mulsd   16(%rdx), %xmm6
    mulsd   %xmm9,  %xmm6
    addsd   %xmm6,  %xmm5
    movsd   56(%rcx), %xmm6         /* flux[i+1][2]                */
    subsd   16(%rcx), %xmm6
    mulsd   %xmm11, %xmm6
    mulsd   %xmm10, %xmm6
    addsd   %xmm6,  %xmm5
    movsd   %xmm5,  %xmm2           /* W[2]                        */

    /* ----------- W[3] (z-momentum) ----------- */
    movsd   (%rsi), %xmm5
    mulsd   24(%rsi), %xmm5
    mulsd   %xmm8,  %xmm5
    movsd   (%rdx), %xmm6
    mulsd   24(%rdx), %xmm6
    mulsd   %xmm9,  %xmm6
    addsd   %xmm6,  %xmm5
    movsd   64(%rcx), %xmm6         /* flux[i+1][3]                */
    subsd   24(%rcx), %xmm6
    mulsd   %xmm11, %xmm6
    mulsd   %xmm10, %xmm6
    addsd   %xmm6,  %xmm5
    movsd   %xmm5,  %xmm3           /* W[3]                        */

    /* ----------- W[4] (total energy density) ----------- */
    movsd   (%rsi), %xmm5
    mulsd   32(%rsi), %xmm5
    mulsd   %xmm8,  %xmm5
    movsd   (%rdx), %xmm6
    mulsd   32(%rdx), %xmm6
    mulsd   %xmm9,  %xmm6
    addsd   %xmm6,  %xmm5
    movsd   72(%rcx), %xmm6         /* flux[i+1][4]                */
    subsd   32(%rcx), %xmm6
    mulsd   %xmm11, %xmm6
    mulsd   %xmm10, %xmm6
    addsd   %xmm6,  %xmm5
    movsd   %xmm5,  %xmm4           /* W[4]                        */

    /* rho' = max(W[0], smalldens)              */
    maxsd   %xmm12, %xmm0

    /* vx', vy', vz', then E' = max(W[4]/rho', smalle) */
    divsd   %xmm0,  %xmm1           /* vx'                         */
    divsd   %xmm0,  %xmm2           /* vy'                         */
    divsd   %xmm0,  %xmm3           /* vz'                         */
    divsd   %xmm0,  %xmm4
    maxsd   %xmm13, %xmm4           /* E'                          */

    /* e' = max(E' - 0.5*(vx'^2 + vy'^2 + vz'^2), smalle) */
    movsd   %xmm1,  %xmm5
    mulsd   %xmm5,  %xmm5           /* vx'^2                       */
    movsd   %xmm2,  %xmm6
    mulsd   %xmm6,  %xmm6           /* vy'^2                       */
    addsd   %xmm6,  %xmm5
    movsd   %xmm3,  %xmm7
    mulsd   %xmm7,  %xmm7           /* vz'^2                       */
    addsd   %xmm7,  %xmm5           /* vx'^2+vy'^2+vz'^2           */
    mulsd   %xmm14, %xmm5           /* 0.5*(...)                   */
    movsd   %xmm4,  %xmm6
    subsd   %xmm5,  %xmm6
    maxsd   %xmm13, %xmm6           /* e'                          */

    /* store updated state (internal energy at offset 40 is written,
       never read) */
    movsd   %xmm0,  (%rdx)
    movsd   %xmm1,  8(%rdx)
    movsd   %xmm2,  16(%rdx)
    movsd   %xmm3,  24(%rdx)
    movsd   %xmm4,  32(%rdx)
    movsd   %xmm6,  40(%rdx)

    addq    $48, %rsi               /* next s0 cell (6 doubles)    */
    addq    $48, %rdx               /* next s  cell (6 doubles)    */
    addq    $40, %rcx               /* next flux face (5 doubles)  */
    decq    %r8
    jne     .Lcell

.Ldone:
    ret
    .size   spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 8
.Lnegmask:
    .quad   0x8000000000000000      /* sign bit, for negating dt/dx */
.Lhalf:
    .quad   0x3FE0000000000000      /* 0.5 */

    .section .note.GNU-stack,"",@progbits
