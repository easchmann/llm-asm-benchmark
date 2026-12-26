/* call-id: 686115 */
        .text
        .globl  spark_rkupdate
        .type   spark_rkupdate, @function

/*
 *  void spark_rkupdate(long n,              %rdi
 *                      const double *s0,    %rsi
 *                      double *s,           %rdx
 *                      const double *flux,  %rcx
 *                      double dt,           %xmm0
 *                      double dx,           %xmm1
 *                      double c1,           %xmm2
 *                      double c2,           %xmm3
 *                      double c3,           %xmm4
 *                      double smalldens,    %xmm5
 *                      double smalle)       %xmm6
 *
 *  Per cell i:
 *      U = c1*U^0 + c2*U^s - (c3*dt/dx)*(F[i+1] - F[i])
 *  with U^r = (rho, rho*vx, rho*vy, rho*vz, rho*q), then
 *      rho+ = max(rho~, smalldens)
 *      u+   = m~ / rho+
 *      q+   = max(smalle, E~ / rho+)
 *      k+   = 0.5*|u+|^2
 *      e+   = max(smalle, q+ - k+)
 *      s[i] = (rho+, u+, q+, e+)
 */
spark_rkupdate:
        .cfi_startproc
        testq   %rdi, %rdi
        jle     .Ldone

        /* t = -(c3*dt)/dx  -- combined flux/dx scaling */
        vmulsd  %xmm0, %xmm4, %xmm7           /* c3*dt                   */
        vdivsd  %xmm1, %xmm7, %xmm7           /* (c3*dt)/dx              */
        vxorpd  %xmm8, %xmm8, %xmm8
        vsubsd  %xmm7, %xmm8, %xmm7           /* t = -(c3*dt)/dx         */

        vmovddup %xmm2, %xmm12                /* a = c1 in both lanes    */
        vmovddup %xmm3, %xmm13                /* b = c2 in both lanes    */
        vmovddup %xmm7, %xmm14                /* t      in both lanes    */
        vmovddup %xmm6, %xmm15                /* smalle in both lanes    */
        /* %xmm5 keeps smalldens (lane 0 used by vmaxsd)                 */

        movq    $0x3fe0000000000000, %rax     /* 0.5                     */
        vmovq   %rax, %xmm11

        xorl    %eax, %eax                    /* i = 0                   */

        .p2align 4
.Lloop:
        /* ---------- conservative state from s0 --------------------- */
        vmovupd (%rsi), %xmm0                 /* rho0 | vx0              */
        vmovupd 16(%rsi), %xmm1               /* vy0  | vz0              */
        vmovsd  32(%rsi), %xmm2               /* q0                      */
        vmovddup %xmm0, %xmm3                 /* rho0 | rho0             */
        vmulpd  %xmm3, %xmm0, %xmm6           /*  *   | rho0*vx0         */
        vblendpd $1, %xmm0, %xmm6, %xmm6      /* rho0 | rho0*vx0         */
        vmulpd  %xmm3, %xmm1, %xmm7           /* rho0*vy0 | rho0*vz0     */
        vmulsd  %xmm0, %xmm2, %xmm8           /* rho0*q0                 */

        /* U = a * U^0 */
        vmulpd  %xmm12, %xmm6, %xmm6
        vmulpd  %xmm12, %xmm7, %xmm7
        vmulsd  %xmm12, %xmm8, %xmm8

        /* ---------- conservative state from s --------------------- */
        vmovupd (%rdx), %xmm0                 /* rhos | vxs              */
        vmovupd 16(%rdx), %xmm1               /* vys  | vzs              */
        vmovsd  32(%rdx), %xmm2               /* qs                      */
        vmovddup %xmm0, %xmm3                 /* rhos | rhos             */
        vmulpd  %xmm3, %xmm0, %xmm9           /*  *   | rhos*vxs         */
        vblendpd $1, %xmm0, %xmm9, %xmm9      /* rhos | rhos*vxs         */
        vmulpd  %xmm3, %xmm1, %xmm10          /* rhos*vys | rhos*vzs     */
        vmulsd  %xmm0, %xmm2, %xmm4           /* rhos*qs                 */

        /* U += b * U^s */
        vfmadd231pd %xmm13, %xmm9, %xmm6
        vfmadd231pd %xmm13, %xmm10, %xmm7
        vfmadd231sd %xmm13, %xmm4, %xmm8

        /* ---------- flux difference F[i+1] - F[i] ------------------ */
        vmovupd 40(%rcx), %xmm0               /* mass | xmom  (face i+1) */
        vmovupd 56(%rcx), %xmm1               /* ymom | zmom             */
        vmovsd  72(%rcx), %xmm2               /* energy                  */
        vsubpd  (%rcx), %xmm0, %xmm0
        vsubpd  16(%rcx), %xmm1, %xmm1
        vmovsd  32(%rcx), %xmm3
        vsubsd  %xmm3, %xmm2, %xmm2

        /* U += t * (F[i+1] - F[i]) */
        vfmadd231pd %xmm14, %xmm0, %xmm6      /* rho~ | mx~              */
        vfmadd231pd %xmm14, %xmm1, %xmm7      /* my~  | mz~              */
        vfmadd231sd %xmm14, %xmm2, %xmm8      /* E~                      */

        /* ---------- primitive recovery ---------------------------- */
        vmaxsd  %xmm5, %xmm6, %xmm0           /* rho+ = max(rho~, dmin)  */
        vmovddup %xmm0, %xmm1                 /* rho+ | rho+             */
        vdivpd  %xmm1, %xmm6, %xmm2           /*  *   | vx+              */
        vdivpd  %xmm1, %xmm7, %xmm3           /* vy+  | vz+              */
        vdivsd  %xmm0, %xmm8, %xmm4           /* E~/rho+                 */
        vmaxsd  %xmm15, %xmm4, %xmm4          /* q+ = max(emin, .)       */

        /* k+ = 0.5*(vx+^2 + vy+^2 + vz+^2) */
        vunpckhpd %xmm2, %xmm2, %xmm9         /* vx+                     */
        vmulsd  %xmm9, %xmm9, %xmm10          /* vx+^2                   */
        vmulpd  %xmm3, %xmm3, %xmm1           /* vy+^2 | vz+^2           */
        vaddsd  %xmm1, %xmm10, %xmm10         /* vx^2 + vy^2             */
        vunpckhpd %xmm1, %xmm1, %xmm1         /* vz+^2                   */
        vaddsd  %xmm1, %xmm10, %xmm10         /* |u+|^2                  */
        vmulsd  %xmm11, %xmm10, %xmm10        /* k+                      */

        /* e+ = max(emin, q+ - k+) */
        vsubsd  %xmm10, %xmm4, %xmm10
        vmaxsd  %xmm15, %xmm10, %xmm10

        /* ---------- store (rho+, vx+, vy+, vz+, q+, e+) ------------ */
        vmovsd  %xmm0, (%rdx)
        vmovsd  %xmm9, 8(%rdx)
        vmovupd %xmm3, 16(%rdx)
        vmovsd  %xmm4, 32(%rdx)
        vmovsd  %xmm10, 40(%rdx)

        addq    $48, %rsi
        addq    $48, %rdx
        addq    $40, %rcx
        incq    %rax
        cmpq    %rdi, %rax
        jl      .Lloop

.Ldone:
        ret
        .cfi_endproc
        .size   spark_rkupdate, .-spark_rkupdate

        .section .note.GNU-stack,"",@progbits
