/*
 * void spark_rkupdate(long n, const double *s0, double *s,
 *                     const double *flux,
 *                     double dt, double dx,
 *                     double c1, double c2, double c3,
 *                     double smalldens, double smalle);
 *
 * x86-64, System V ABI, AT&T syntax, AVX/SSE2 only, no calls.
 *
 *   %rdi = n          %rsi = s0        %rdx = s        %rcx = flux
 *   %xmm0 = dt        %xmm1 = dx       %xmm2 = c1      %xmm3 = c2
 *   %xmm4 = c3        %xmm5 = smalldens %xmm6 = smalle
 *
 * Registers held invariant across the loop:
 *   xmm11 = [c1,c1]        xmm12 = [c2,c2]        xmm13 = [fac,fac]
 *   xmm14 = [smalldens,smalldens]  xmm15 = [smalle,smalle]  xmm10 = [1.0,1.0]
 *
 * Layout inside a cell : rho, ux, uy, uz, etot, eint   (6 doubles, 48 bytes)
 * Layout inside a face : mass, px, py, pz, energy     (5 doubles, 40 bytes)
 */

        .text
        .p2align 4
        .globl  spark_rkupdate
        .type   spark_rkupdate, @function
spark_rkupdate:
        testq   %rdi, %rdi
        jle     .Lreturn

        /* fac = (c3 * dt) / dx   -> later multiplied by flux differences */
        vmulsd  %xmm4, %xmm0, %xmm8
        vdivsd  %xmm1, %xmm8, %xmm8

        /* broadcast loop invariants */
        vunpcklpd %xmm2, %xmm2, %xmm11          /* [c1, c1] */
        vunpcklpd %xmm3, %xmm3, %xmm12          /* [c2, c2] */
        vunpcklpd %xmm8, %xmm8, %xmm13          /* [fac, fac] */
        vunpcklpd %xmm5, %xmm5, %xmm14          /* [smalldens, smalldens] */
        vunpcklpd %xmm6, %xmm6, %xmm15          /* [smalle, smalle] */
        vmovupd  .LCone(%rip), %xmm10           /* [1.0, 1.0] */

        .p2align 4
.Lloop:
        /* ---------- conserved values built from s0 ---------- */
        vmovupd  0(%rsi), %xmm0                 /* [rho0, ux0] */
        vmovupd 16(%rsi), %xmm1                 /* [uy0,  uz0] */
        vmovsd  32(%rsi), %xmm2                 /* etot0       */

        vshufpd   $0, %xmm0, %xmm10, %xmm4      /* [1.0, rho0] */
        vmulpd    %xmm4, %xmm0, %xmm5           /* [rho0, rho0*ux0] */
        vunpcklpd %xmm0, %xmm0, %xmm3           /* [rho0, rho0] */
        vmulpd    %xmm3, %xmm1, %xmm6           /* [rho0*uy0, rho0*uz0] */
        vmulsd    %xmm3, %xmm2, %xmm7           /* rho0 * etot0 */

        vmulpd    %xmm11, %xmm5, %xmm5          /* c1 * ... */
        vmulpd    %xmm11, %xmm6, %xmm6
        vmulsd    %xmm11, %xmm7, %xmm7

        /* ---------- conserved values built from s ---------- */
        vmovupd  0(%rdx), %xmm8                 /* [rho, ux] */
        vmovupd 16(%rdx), %xmm9                 /* [uy,  uz] */
        vmovsd  32(%rdx), %xmm2                 /* etot      */

        vshufpd   $0, %xmm8, %xmm10, %xmm4      /* [1.0, rho] */
        vmulpd    %xmm4, %xmm8, %xmm0           /* [rho, rho*ux] */
        vunpcklpd %xmm8, %xmm8, %xmm3           /* [rho, rho] */
        vmulpd    %xmm3, %xmm9, %xmm1           /* [rho*uy, rho*uz] */
        vmulsd    %xmm3, %xmm2, %xmm2           /* rho * etot */

        vmulpd    %xmm12, %xmm0, %xmm0          /* c2 * ... */
        vmulpd    %xmm12, %xmm1, %xmm1
        vmulsd    %xmm12, %xmm2, %xmm2

        /* combined conserved values */
        vaddpd    %xmm0, %xmm5, %xmm5           /* [mass, momx] */
        vaddpd    %xmm1, %xmm6, %xmm6           /* [momy, momz] */
        vaddsd    %xmm2, %xmm7, %xmm7           /* energy      */

        /* ---------- subtract fac * (right face - left face) ---------- */
        vmovupd  0(%rcx), %xmm0                 /* left : [Flm, Flpx] */
        vmovupd 40(%rcx), %xmm2                 /* right: [Frm, Frpx] */
        vmovupd 16(%rcx), %xmm3                 /* left : [Fly, Flz]  */
        vmovupd 56(%rcx), %xmm4                 /* right: [Fry, Frz]  */
        vmovsd  32(%rcx), %xmm8                 /* left : energy      */
        vmovsd  72(%rcx), %xmm9                 /* right: energy      */

        vsubpd    %xmm0, %xmm2, %xmm0           /* [Frm-Flm, Frpx-Flpx] */
        vmulpd    %xmm13, %xmm0, %xmm0
        vsubpd    %xmm3, %xmm4, %xmm3           /* [Fry-Fly, Frz-Flz] */
        vmulpd    %xmm13, %xmm3, %xmm3
        vsubsd    %xmm8, %xmm9, %xmm8           /* Fre - Fle */
        vmulsd    %xmm13, %xmm8, %xmm8

        vsubpd    %xmm0, %xmm5, %xmm5           /* [mass, momx] */
        vsubpd    %xmm3, %xmm6, %xmm6           /* [momy, momz] */
        vsubsd    %xmm8, %xmm7, %xmm7           /* energy      */

        /* ---------- derive the new cell state ---------- */
        vmaxsd    %xmm14, %xmm5, %xmm8          /* rho = max(mass, smalldens) */
        vunpcklpd %xmm8, %xmm8, %xmm9           /* [rho, rho] */
        vunpckhpd %xmm5, %xmm5, %xmm0           /* [momx, momx] */
        vdivsd    %xmm8, %xmm0, %xmm0           /* ux = momx / rho */
        vdivpd    %xmm9, %xmm6, %xmm3           /* [uy, uz] = [momy, momz] / rho */

        vdivsd    %xmm8, %xmm7, %xmm7           /* energy / rho */
        vmaxsd    %xmm15, %xmm7, %xmm7          /* etot = max(energy/rho, smalle) */

        /* internal energy = max(etot - 0.5*(ux^2+uy^2+uz^2), smalle) */
        vmulpd    %xmm3, %xmm3, %xmm4           /* [uy^2, uz^2] */
        vmulsd    %xmm0, %xmm0, %xmm1           /* ux^2 */
        vaddsd    %xmm4, %xmm1, %xmm1           /* ux^2 + uy^2 */
        vunpckhpd %xmm4, %xmm4, %xmm5           /* [uz^2, uz^2] */
        vaddsd    %xmm5, %xmm1, %xmm1           /* ux^2 + uy^2 + uz^2 */
        vmulsd    .LChalf(%rip), %xmm1, %xmm1   /* half the squared speed */
        vsubsd    %xmm1, %xmm7, %xmm2           /* etot - speed^2/2 */
        vmaxsd    %xmm15, %xmm2, %xmm2          /* eint */

        /* ---------- store the updated cell ---------- */
        vmovsd    %xmm8,  0(%rdx)               /* density */
        vmovsd    %xmm0,  8(%rdx)               /* x-velocity */
        vmovupd   %xmm3, 16(%rdx)               /* y-velocity, z-velocity */
        vmovsd    %xmm7, 32(%rdx)               /* total energy per mass */
        vmovsd    %xmm2, 40(%rdx)               /* internal energy per mass */

        /* next cell */
        addq      $48, %rsi
        addq      $48, %rdx
        addq      $40, %rcx
        decq      %rdi
        jnz       .Lloop

.Lreturn:
        ret
        .size   spark_rkupdate, .-spark_rkupdate

        .section .rodata
        .p2align 4
.LCone:
        .double 1.0
        .double 1.0
        .p2align 3
.LChalf:
        .double 0.5

        .section .note.GNU-stack,"",@progbits
