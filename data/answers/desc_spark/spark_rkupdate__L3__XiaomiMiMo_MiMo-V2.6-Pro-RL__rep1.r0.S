/*
 * spark_rkupdate -- x86-64 AVX implementation
 *
 * void spark_rkupdate(long n, const double *s0, double *s,
 *                     const double *flux, double dt, double dx,
 *                     double c1, double c2, double c3,
 *                     double smalldens, double smalle);
 *
 * System V AMD64 arguments:
 *    rdi       = n
 *    rsi       = s0          (6 doubles per cell)
 *    rdx       = s           (6 doubles per cell, updated in place)
 *    rcx       = flux        (5 doubles per face, n+1 faces)
 *    xmm0      = dt
 *    xmm1      = dx
 *    xmm2      = c1
 *    xmm3      = c2
 *    xmm4      = c3
 *    xmm5      = smalldens
 *    xmm6      = smalle
 *
 * Per cell i the five conserved values
 *    (rho, rho*vx, rho*vy, rho*vz, rho*etot)
 * are built from s0 and from s and combined as
 *    U = c1*U0 + c2*Us - (c3*dt/dx)*(F_right - F_left)
 * with the new density clamped below by smalldens, the velocities being
 * U[1..3]/rho, the total energy per mass max(U[4]/rho, smalle) and the
 * internal energy per mass max(etot - 0.5*|v|^2, smalle).
 *
 * Register use during the loop (all caller saved):
 *   ymm15 = (c1,c1,c1,c1)   ymm14 = (c2,c2,c2,c2)   ymm13 = (t,t,t,t)
 *   xmm10 = smalldens        xmm11 = smalle          xmm12 = 0.5
 *   ymm1  = conserved components 1..4 of the cell (then velocities/etot)
 *   ymm3  = s0/s conserved parts
 *   ymm5  = scaled flux difference
 *   xmm7  = mass (new density)   xmm8, xmm9 = temporaries
 */

    .section .rodata
    .align 8
.LC0:
    .double 0.5

    .text
    .p2align 4
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function
spark_rkupdate:

    /* t = c3 * (dt / dx) */
    vmovsd          %xmm0, %xmm8
    vdivsd          %xmm1, %xmm8, %xmm8             /* dt/dx          */
    vmulsd          %xmm4, %xmm8, %xmm8             /* t = c3*dt/dx   */

    vbroadcastsd    %xmm2, %ymm15                   /* c1             */
    vbroadcastsd    %xmm3, %ymm14                   /* c2             */
    vbroadcastsd    %xmm8, %ymm13                   /* t              */
    vmovsd          %xmm5, %xmm10                   /* smalldens      */
    vmovsd          %xmm6, %xmm11                   /* smalle         */
    vmovsd          .LC0(%rip), %xmm12              /* 0.5            */

    testq           %rdi, %rdi
    jle             .Ldone

    .p2align 4
.Lloop:
    /* A = rho0 * (vx0, vy0, vz0, e0)  -- s0 conserved components 1..4 */
    vmovupd         8(%rsi), %ymm1
    vbroadcastsd    (%rsi), %ymm2
    vmulpd          %ymm2, %ymm1, %ymm1

    /* B = rhos * (vx, vy, vz, e)      -- s  conserved components 1..4 */
    vmovupd         8(%rdx), %ymm3
    vbroadcastsd    (%rdx), %ymm4
    vmulpd          %ymm4, %ymm3, %ymm3

    /* flux difference for components 1..4 (right face - left face)    */
    vmovupd         48(%rcx), %ymm5                 /* face i+1 comp 1..4 */
    vmovupd          8(%rcx), %ymm6                 /* face i   comp 1..4 */
    vsubpd          %ymm6, %ymm5, %ymm5
    vmulpd          %ymm13, %ymm5, %ymm5            /* t * dF         */

    /* combined conserved values 1..4 */
    vmulpd          %ymm15, %ymm1, %ymm1            /* c1 * A         */
    vmulpd          %ymm14, %ymm3, %ymm3            /* c2 * B         */
    vaddpd          %ymm3, %ymm1, %ymm1
    vsubpd          %ymm5, %ymm1, %ymm1             /* U1..U4         */

    /* mass component (scalar) */
    vmovsd          (%rsi), %xmm7                   /* rho0           */
    vmulsd          %xmm15, %xmm7, %xmm7            /* c1 * rho0      */
    vmovsd          (%rdx), %xmm8                   /* rhos           */
    vmulsd          %xmm14, %xmm8, %xmm8            /* c2 * rhos      */
    vaddsd          %xmm8, %xmm7, %xmm7
    vmovsd          40(%rcx), %xmm9                 /* face i+1 mass  */
    vsubsd          (%rcx), %xmm9, %xmm9            /* dF mass        */
    vmulsd          %xmm13, %xmm9, %xmm9            /* t * dF mass    */
    vsubsd          %xmm9, %xmm7, %xmm7             /* U0             */
    vmaxsd          %xmm10, %xmm7, %xmm7            /* new rho        */
    vmovsd          %xmm7, (%rdx)                   /* s[6i+0]        */

    /* velocities and total energy per mass = U / new rho */
    vbroadcastsd    %xmm7, %ymm2
    vdivpd          %ymm2, %ymm1, %ymm1             /* (vx,vy,vz,etot)*/
    vmovupd         %ymm1, 8(%rdx)                  /* s[6i+1..4] tmp */
    vextractf128    $1, %ymm1, %xmm9                /* (vz, etot)     */
    vpermilpd       $1, %xmm9, %xmm9                /* (etot, vz)     */
    vmaxsd          %xmm11, %xmm9, %xmm9            /* clamp to smalle*/
    vmovsd          %xmm9, 32(%rdx)                 /* s[6i+4]        */

    /* internal energy per mass */
    vmovsd          8(%rdx), %xmm8                  /* vx             */
    vmulsd          %xmm8, %xmm8, %xmm8
    vmovsd          16(%rdx), %xmm7                 /* vy             */
    vmulsd          %xmm7, %xmm7, %xmm7
    vaddsd          %xmm7, %xmm8, %xmm8
    vmovsd          24(%rdx), %xmm7                 /* vz             */
    vmulsd          %xmm7, %xmm7, %xmm7
    vaddsd          %xmm7, %xmm8, %xmm8             /* |v|^2          */
    vmulsd          %xmm12, %xmm8, %xmm8            /* 0.5*|v|^2      */
    vsubsd          %xmm8, %xmm9, %xmm9             /* etot - 0.5|v|^2*/
    vmaxsd          %xmm11, %xmm9, %xmm9            /* clamp to smalle*/
    vmovsd          %xmm9, 40(%rdx)                 /* s[6i+5]        */

    /* next cell */
    addq            $48, %rsi
    addq            $48, %rdx
    addq            $40, %rcx
    decq            %rdi
    jnz             .Lloop

.Ldone:
    vzeroupper
    ret

    .size   spark_rkupdate, .-spark_rkupdate

    .section .note.GNU-stack,"",@progbits
