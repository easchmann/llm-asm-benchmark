/*
 * void spark_rkupdate(long n, const double *s0, double *s,
 *                     const double *flux, double dt, double dx,
 *                     double c1, double c2, double c3,
 *                     double smalldens, double smalle);
 *
 * System V AMD64 ABI:
 *   rdi = n, rsi = s0, rdx = s, rcx = flux
 *   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
 *   xmm5 = smalldens, xmm6 = smalle
 *
 * per cell i (byte offsets inside a cell = 48 bytes, flux face = 40 bytes):
 *   U0 = (rho0, rho0*V0),  Us = (rhos, rhos*Vs),  V = (vx,vy,vz,q)
 *   DF = (F+ - F-)/dx
 *   U  = c1*U0 + c2*Us + theta*(-DF),   theta = c3*dt
 *   rho+ = max(rho~, smalldens)
 *   (ux,uy,uz,q~) = (mx,my,mz,E~)/rho+
 *   q+ = max(smalle, q~)
 *   k+ = 0.5*(ux*ux + uy*uy + uz*uz)
 *   e+ = max(smalle, q+ - k+)
 *
 * The 5-component state/flux vectors are handled with AVX (4 doubles),
 * the density/energy bookkeeping with scalar SSE code.  One cell per
 * iteration, so there is no tail handling and no over-read of any array.
 */

    .text
    .p2align 4
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function
spark_rkupdate:

    /* ---- stack frame with broadcast constants -----------------------
     *   0(%rsp)   : c1         x 4
     *  32(%rsp)   : c2         x 4
     *  64(%rsp)   : theta      x 4   ( = c3*dt )
     *  96(%rsp)   : dx         x 4
     * 128(%rsp)   : smalldens  x 4
     * 160(%rsp)   : smalle     x 4
     * 192(%rsp)   : 0.5
     */
    subq    $208, %rsp

    vmovddup    %xmm2, %xmm8                 /* c1 */
    vinsertf128 $1, %xmm8, %ymm8, %ymm8
    vmovups     %ymm8, (%rsp)

    vmovddup    %xmm3, %xmm8                 /* c2 */
    vinsertf128 $1, %xmm8, %ymm8, %ymm8
    vmovups     %ymm8, 32(%rsp)

    vmulsd      %xmm0, %xmm4, %xmm8          /* theta = c3*dt */
    vmovddup    %xmm8, %xmm8
    vinsertf128 $1, %xmm8, %ymm8, %ymm8
    vmovups     %ymm8, 64(%rsp)

    vmovddup    %xmm1, %xmm8                 /* dx */
    vinsertf128 $1, %xmm8, %ymm8, %ymm8
    vmovups     %ymm8, 96(%rsp)

    vmovddup    %xmm5, %xmm8                 /* smalldens */
    vinsertf128 $1, %xmm8, %ymm8, %ymm8
    vmovups     %ymm8, 128(%rsp)

    vmovddup    %xmm6, %xmm8                 /* smalle */
    vinsertf128 $1, %xmm8, %ymm8, %ymm8
    vmovups     %ymm8, 160(%rsp)

    movabsq     $0x3FE0000000000000, %rax    /* 0.5 */
    movq        %rax, 192(%rsp)

    testq       %rdi, %rdi
    jle         .Ldone

    .p2align 4
.Lloop:

    /* ---------- flux difference for components 1..4 ---------------- */
    vmovups     8(%rcx),  %xmm1              /* (px-, py-)     */
    vmovups     24(%rcx), %xmm2              /* (pz-, E-)      */
    vmovups     48(%rcx), %xmm3              /* (px+, py+)     */
    vmovups     64(%rcx), %xmm4              /* (pz+, E+)      */
    vinsertf128 $1, %xmm2, %ymm1, %ymm1      /* F- = (px-,py-,pz-,E-) */
    vinsertf128 $1, %xmm4, %ymm3, %ymm3      /* F+ = (px+,py+,pz+,E+) */
    vsubpd      %ymm1, %ymm3, %ymm3          /* F+ - F-        */
    vdivpd      96(%rsp), %ymm3, %ymm3       /* DF[1..4]       */

    /* ---------- flux difference for the mass component ------------- */
    vmovsd      (%rcx),  %xmm9               /* fm             */
    vmovsd      40(%rcx), %xmm1              /* fp             */
    vsubsd      %xmm9, %xmm1, %xmm9          /* fp - fm        */
    vdivsd      96(%rsp), %xmm9, %xmm9       /* DF0            */

    /* ---------- cell states ---------------------------------------- */
    vmovsd      (%rsi), %xmm7                /* rho0           */
    vmovsd      (%rdx), %xmm8                /* rhos           */
    vmovups     8(%rsi), %ymm5               /* V0 = (vx,vy,vz,q)_0 */
    vmovups     8(%rdx), %ymm6               /* Vs = (vx,vy,vz,q)   */

    /* conservative vectors, components 1..4 */
    vmovddup    %xmm7, %xmm1
    vinsertf128 $1, %xmm1, %ymm1, %ymm1      /* rho0 x4 */
    vmulpd      %ymm1, %ymm5, %ymm5          /* U0[1..4] = rho0*V0 */
    vmovddup    %xmm8, %xmm2
    vinsertf128 $1, %xmm2, %ymm2, %ymm2      /* rhos x4 */
    vmulpd      %ymm2, %ymm6, %ymm6          /* Us[1..4] = rhos*Vs */

    /* ---------- U = c1*U0 + c2*Us - theta*DF (components 1..4) ----- */
    vmulpd      (%rsp),  %ymm5, %ymm5        /* c1*U0          */
    vmulpd      32(%rsp), %ymm6, %ymm6       /* c2*Us          */
    vaddpd      %ymm6, %ymm5, %ymm5
    vmulpd      64(%rsp), %ymm3, %ymm3       /* theta*DF       */
    vsubpd      %ymm3, %ymm5, %ymm5          /* (mx,my,mz,E~)  */

    /* ---------- density update ------------------------------------- */
    vmulsd      (%rsp),  %xmm7, %xmm7        /* c1*rho0        */
    vmulsd      32(%rsp), %xmm8, %xmm8       /* c2*rhos        */
    vaddsd      %xmm8, %xmm7, %xmm7
    vmulsd      64(%rsp), %xmm9, %xmm9       /* theta*DF0      */
    vsubsd      %xmm9, %xmm7, %xmm9          /* rho~           */
    vmaxsd      128(%rsp), %xmm9, %xmm9      /* rho+ = max(rho~, smalldens) */

    /* ---------- u+ = m~/rho+, q~ = E~/rho+ ------------------------- */
    vmovddup    %xmm9, %xmm1
    vinsertf128 $1, %xmm1, %ymm1, %ymm1      /* rho+ x4        */
    vdivpd      %ymm1, %ymm5, %ymm5          /* (ux,uy,uz,q)   */

    vmovsd      %xmm9, (%rdx)                /* rho+           */
    vmovups     %ymm5, 8(%rdx)               /* ux,uy,uz,(q)   */

    /* ---------- q+ = max(smalle, q) -------------------------------- */
    vmulpd      %ymm5, %ymm5, %ymm2          /* (ux^2,uy^2,uz^2,q^2) */
    vextractf128 $1, %ymm5, %xmm4            /* (uz, q)        */
    vunpckhpd   %xmm4, %xmm4, %xmm4          /* (q, q)         */
    vmaxsd      160(%rsp), %xmm4, %xmm4      /* q+             */

    /* ---------- k+ = 0.5*(ux^2+uy^2+uz^2) -------------------------- */
    vextractf128 $1, %ymm2, %xmm3            /* (uz^2, q^2)    */
    vmovapd     %xmm2, %xmm1                 /* (ux^2, uy^2)   */
    vunpckhpd   %xmm1, %xmm1, %xmm1          /* (uy^2, uy^2)   */
    vaddsd      %xmm2, %xmm1, %xmm1          /* ux^2+uy^2      */
    vaddsd      %xmm3, %xmm1, %xmm1          /* + uz^2         */
    vmulsd      192(%rsp), %xmm1, %xmm1      /* k+             */

    /* ---------- e+ = max(smalle, q+ - k+) -------------------------- */
    vsubsd      %xmm1, %xmm4, %xmm0          /* q+ - k+        */
    vmaxsd      160(%rsp), %xmm0, %xmm0      /* e+             */

    vmovsd      %xmm4, 32(%rdx)              /* q+             */
    vmovsd      %xmm0, 40(%rdx)              /* e+             */

    /* ---------- next cell ------------------------------------------ */
    addq        $48, %rsi
    addq        $48, %rdx
    addq        $40, %rcx
    decq        %rdi
    jnz         .Lloop

.Ldone:
    vzeroupper
    addq        $208, %rsp
    ret

    .size   spark_rkupdate, .-spark_rkupdate

    .section .note.GNU-stack,"",@progbits
