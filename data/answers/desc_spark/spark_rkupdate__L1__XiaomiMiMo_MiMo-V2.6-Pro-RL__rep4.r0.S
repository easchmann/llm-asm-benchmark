/*
 * void spark_rkupdate(long n, const double *s0, double *s,
 *                     const double *flux,
 *                     double dt, double dx,
 *                     double c1, double c2, double c3,
 *                     double smalldens, double smalle);
 *
 * System V AMD64 ABI:
 *   rdi = n, rsi = s0, rdx = s, rcx = flux
 *   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
 *   xmm5 = smalldens, xmm6 = smalle
 *
 * Uses only SSE2 + AVX (no AVX2 / AVX-512).
 *
 * Persistent register allocation:
 *   ymm8  = d = -(dt/dx)  (broadcast to 4 lanes), xmm8 = d
 *   ymm9  = c3 broadcast,  xmm9 = c3
 *   ymm10 = c1 broadcast,  xmm10 = c1
 *   ymm11 = c2 broadcast,  xmm11 = c2
 *   ymm12 = [1.0, 0, 0, 0]  (only lane 0 is used to build (1,vx,vy,vz))
 *   xmm13 = smalldens
 *   xmm14 = smalle
 *   xmm15 = 0.5
 *   ymm/xmm0..7 are temporaries (xmm7 holds W[4] while the vector part runs)
 */

        .text
        .p2align 4
        .globl  spark_rkupdate
        .type   spark_rkupdate, @function
spark_rkupdate:
        subq    $48, %rsp

        /* d = -(dt / dx) */
        vdivsd  %xmm1, %xmm0, %xmm8          /* xmm8 = dt/dx       */
        vxorpd  %xmm7, %xmm7, %xmm7
        vsubsd  %xmm8, %xmm7, %xmm8          /* xmm8 = -(dt/dx)    */

        /* broadcast the scalar coefficients to all four lanes */
        vmovsd  %xmm8, 8(%rsp)               /* d (slot reused later) */
        vbroadcastsd 8(%rsp), %ymm8
        vmovsd  %xmm4, 16(%rsp)              /* c3 */
        vbroadcastsd 16(%rsp), %ymm9
        vmovsd  %xmm2, 24(%rsp)              /* c1 */
        vbroadcastsd 24(%rsp), %ymm10
        vmovsd  %xmm3, 32(%rsp)              /* c2 */
        vbroadcastsd 32(%rsp), %ymm11

        vmovaps %xmm5, %xmm13                /* smalldens */
        vmovaps %xmm6, %xmm14                /* smalle    */
        vmovsd  .LC0(%rip), %xmm15           /* 0.5       */
        vmovsd  .LC1(%rip), %xmm12           /* 1.0 in lane 0 */

        testq   %rdi, %rdi
        jle     .Ldone

        .p2align 4
.Lloop:
        /*
         * ---- component 4 (specific total energy), scalar ----
         * W[4] = c1*(rho0*E0) + c2*(rho*E) + c3*(d*(fluxR[4]-fluxL[4]))
         */
        vmovsd  32(%rcx), %xmm1              /* flux[i][4]   */
        vmovsd  72(%rcx), %xmm2              /* flux[i+1][4] */
        vsubsd  %xmm1, %xmm2, %xmm2
        vmulsd  %xmm8, %xmm2, %xmm2
        vmulsd  %xmm9, %xmm2, %xmm2          /* h[4]                 */

        vmovsd  (%rsi), %xmm1                /* rho0 */
        vmovsd  32(%rsi), %xmm3              /* E0   */
        vmulsd  %xmm3, %xmm1, %xmm3
        vmulsd  %xmm10, %xmm3, %xmm3         /* c1*U0[4]             */

        vmovsd  (%rdx), %xmm4                /* rho */
        vmovsd  32(%rdx), %xmm5              /* E   */
        vmulsd  %xmm5, %xmm4, %xmm5
        vmulsd  %xmm11, %xmm5, %xmm5         /* c2*Us[4]             */

        vaddsd  %xmm5, %xmm3, %xmm3
        vaddsd  %xmm2, %xmm3, %xmm7          /* W[4] (kept in xmm7)  */

        /*
         * ---- components 0..3, 4-wide ----
         */
        vmovupd (%rsi), %ymm0                /* [rho0, vx0, vy0, vz0] */
        vmovupd (%rdx), %ymm2                /* [rho,  vx,  vy,  vz ] */
        vmovupd (%rcx), %ymm4                /* flux[i][0..3]         */
        vmovupd 40(%rcx), %ymm6              /* flux[i+1][0..3]       */

        vblendpd $1, %ymm12, %ymm0, %ymm0    /* [1, vx0, vy0, vz0]    */
        vblendpd $1, %ymm12, %ymm2, %ymm2    /* [1, vx,  vy,  vz ]    */

        vbroadcastsd (%rsi), %ymm1           /* rho0 x 4              */
        vbroadcastsd (%rdx), %ymm3           /* rho  x 4              */

        vmulpd  %ymm1, %ymm0, %ymm0          /* U0 = rho0*(1,vx0,.)   */
        vmulpd  %ymm3, %ymm2, %ymm2          /* Us = rho *(1,vx,.)    */
        vmulpd  %ymm10, %ymm0, %ymm0         /* c1*U0                 */
        vmulpd  %ymm11, %ymm2, %ymm2         /* c2*Us                 */
        vaddpd  %ymm2, %ymm0, %ymm0

        vsubpd  %ymm4, %ymm6, %ymm6          /* flux[i+1]-flux[i]     */
        vmulpd  %ymm8, %ymm6, %ymm6
        vmulpd  %ymm9, %ymm6, %ymm6          /* h[0..3]               */
        vaddpd  %ymm6, %ymm0, %ymm0          /* W[0..3]               */

        /* rho' = max(W[0], smalldens) */
        vmaxsd  %xmm13, %xmm0, %xmm5
        vmovsd  %xmm5, 8(%rsp)               /* (slot of d, no longer needed) */
        vbroadcastsd 8(%rsp), %ymm5

        /* vx', vy', vz' = W[1..3] / rho'  (lane 0 is discarded) */
        vdivpd  %ymm5, %ymm0, %ymm3
        vblendpd $1, %ymm5, %ymm3, %ymm3     /* [rho', vx', vy', vz'] */
        vmovupd %ymm3, (%rdx)                /* store s[i][0..3]      */

        /* kin = 0.5*(vx'^2 + vy'^2 + vz'^2) */
        vextractf128 $1, %ymm3, %xmm2        /* [vy', vz']            */
        vunpckhpd %xmm3, %xmm3, %xmm1        /* vx'                   */
        vmulsd  %xmm1, %xmm1, %xmm1          /* vx'^2                 */
        vmulpd  %xmm2, %xmm2, %xmm2          /* [vy'^2, vz'^2]        */
        vaddsd  %xmm2, %xmm1, %xmm1          /* vx'^2 + vy'^2         */
        vunpckhpd %xmm2, %xmm2, %xmm4        /* vz'^2                 */
        vaddsd  %xmm4, %xmm1, %xmm1          /* ... + vz'^2           */
        vmulsd  %xmm15, %xmm1, %xmm1         /* * 0.5                 */

        /* E' = max(W[4]/rho', smalle) */
        vdivsd  %xmm5, %xmm7, %xmm6
        vmaxsd  %xmm14, %xmm6, %xmm6
        vmovsd  %xmm6, 32(%rdx)              /* store s[i][4] = E'    */

        /* e' = max(E' - kin, smalle) */
        vsubsd  %xmm1, %xmm6, %xmm6
        vmaxsd  %xmm14, %xmm6, %xmm6
        vmovsd  %xmm6, 40(%rdx)              /* store s[i][5] = e'    */

        addq    $48, %rsi                    /* next cell: 6 doubles  */
        addq    $48, %rdx
        addq    $40, %rcx                    /* next face: 5 doubles  */
        subq    $1, %rdi
        jne     .Lloop

.Ldone:
        addq    $48, %rsp
        ret
        .size   spark_rkupdate, .-spark_rkupdate

        .section .rodata
        .align 8
.LC0:
        .quad   0x3fe0000000000000           /* 0.5 */
.LC1:
        .quad   0x3ff0000000000000           /* 1.0 */
