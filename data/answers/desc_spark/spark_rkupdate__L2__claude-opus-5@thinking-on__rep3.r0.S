/* spark_rkupdate: Runge-Kutta stage update (call-id: 571884)
 *
 * void spark_rkupdate(long n, const double *s0, double *s,
 *                     const double *flux, double dt, double dx,
 *                     double c1, double c2, double c3,
 *                     double smalldens, double smalle)
 *
 * SysV AMD64:
 *   rdi = n, rsi = s0, rdx = s, rcx = flux
 *   xmm0 = dt, xmm1 = dx, xmm2 = c1(a), xmm3 = c2(b), xmm4 = c3(c),
 *   xmm5 = smalldens, xmm6 = smalle
 *
 * Layout: 6 doubles per cell (rho, vx, vy, vz, q, e)
 *         flux: 5 doubles per face, n+1 faces
 */

        .text
        .globl  spark_rkupdate
        .type   spark_rkupdate, @function
        .p2align 4
spark_rkupdate:
        testq   %rdi, %rdi
        jle     .Ldone

        /* theta = c3 * dt */
        vmulsd  %xmm0, %xmm4, %xmm4             /* xmm4 = c3*dt = theta */

        /* broadcast the loop-invariant scalars */
        vbroadcastsd %xmm4, %ymm15              /* theta   (xmm15 = theta) */
        vbroadcastsd %xmm1, %ymm11              /* dx      (xmm11 = dx)    */
        vbroadcastsd %xmm2, %ymm13              /* a       (xmm13 = a)     */
        vbroadcastsd %xmm3, %ymm14              /* b       (xmm14 = b)     */

        /* ymm12 = (-inf, -inf, -inf, smalle) : max-mask applying smalle
           only to the energy lane, leaving the velocity lanes untouched */
        vbroadcastsd %xmm6, %ymm12
        vblendpd $0x7, .LCninf(%rip), %ymm12, %ymm12

        vmovsd  .LChalf(%rip), %xmm7            /* 0.5 */
        /* xmm5 = smalldens, xmm6 = smalle kept as given */

        .p2align 4
.Lloop:
        /* ---- density component ------------------------------------- */
        vmovsd  (%rcx), %xmm8                   /* F^-_rho               */
        vsubsd  40(%rcx), %xmm8, %xmm8          /* F^-_rho - F^+_rho     */
        vdivsd  %xmm11, %xmm8, %xmm8            /* /dx                   */
        vmulsd  %xmm15, %xmm8, %xmm8            /* *theta                */

        vmovsd  (%rsi), %xmm9                   /* rho^0                 */
        vmovsd  (%rdx), %xmm10                  /* rho^s                 */
        vmulsd  %xmm13, %xmm9, %xmm0            /* a*rho^0               */
        vmulsd  %xmm14, %xmm10, %xmm1           /* b*rho^s               */
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm8, %xmm0, %xmm0             /* rho~                  */
        vmaxsd  %xmm5, %xmm0, %xmm0             /* rho+ = max(rho~,smalldens) */

        /* ---- momentum + energy (4 lanes: mx, my, mz, E) ------------- */
        vbroadcastsd %xmm9, %ymm1               /* rho^0                 */
        vmulpd  8(%rsi), %ymm1, %ymm1           /* rho^0*(vx,vy,vz,q)^0  */
        vmulpd  %ymm13, %ymm1, %ymm1            /* * a                   */

        vbroadcastsd %xmm10, %ymm2              /* rho^s                 */
        vmulpd  8(%rdx), %ymm2, %ymm2           /* rho^s*(vx,vy,vz,q)^s  */
        vmulpd  %ymm14, %ymm2, %ymm2            /* * b                   */
        vaddpd  %ymm2, %ymm1, %ymm1

        vmovupd 8(%rcx), %ymm2                  /* F^-  (mx,my,mz,E)     */
        vsubpd  48(%rcx), %ymm2, %ymm2          /* F^- - F^+             */
        vdivpd  %ymm11, %ymm2, %ymm2            /* /dx                   */
        vmulpd  %ymm15, %ymm2, %ymm2            /* *theta                */
        vaddpd  %ymm2, %ymm1, %ymm1             /* (m~x,m~y,m~z,E~)      */

        /* divide by rho+ : (ux,uy,uz, E~/rho+) */
        vbroadcastsd %xmm0, %ymm2
        vdivpd  %ymm2, %ymm1, %ymm1
        /* clamp only the energy lane: q+ = max(E~/rho+, smalle) */
        vmaxpd  %ymm12, %ymm1, %ymm1

        /* ---- kinetic energy k+ = 0.5*(ux^2+uy^2+uz^2) --------------- */
        vmulpd  %ymm1, %ymm1, %ymm2             /* (ux^2,uy^2,uz^2,q+^2) */
        vextractf128 $1, %ymm2, %xmm3           /* (uz^2, q+^2)          */
        vhaddpd %xmm2, %xmm2, %xmm2             /* ux^2+uy^2             */
        vaddsd  %xmm3, %xmm2, %xmm2             /* +uz^2                 */
        vmulsd  %xmm7, %xmm2, %xmm2             /* k+                    */

        /* ---- e+ = max(smalle, q+ - k+) ------------------------------ */
        vextractf128 $1, %ymm1, %xmm3           /* (uz, q+)              */
        vunpckhpd %xmm3, %xmm3, %xmm3           /* q+                    */
        vsubsd  %xmm2, %xmm3, %xmm3             /* q+ - k+               */
        vmaxsd  %xmm6, %xmm3, %xmm3             /* e+                    */

        /* ---- store (rho+, ux, uy, uz, q+, e+) ---------------------- */
        vmovsd  %xmm0, (%rdx)
        vmovupd %ymm1, 8(%rdx)
        vmovsd  %xmm3, 40(%rdx)

        addq    $48, %rsi
        addq    $48, %rdx
        addq    $40, %rcx
        decq    %rdi
        jne     .Lloop

        vzeroupper
.Ldone:
        ret
        .size   spark_rkupdate, .-spark_rkupdate

        .section .rodata
        .p2align 5
.LCninf:
        .quad   0xFFF0000000000000
        .quad   0xFFF0000000000000
        .quad   0xFFF0000000000000
        .quad   0xFFF0000000000000
.LChalf:
        .double 0.5

        .section .note.GNU-stack,"",@progbits
