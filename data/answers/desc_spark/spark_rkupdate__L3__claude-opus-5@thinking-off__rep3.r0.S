    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

/* void spark_rkupdate(long n, const double *s0, double *s,
                       const double *flux, double dt, double dx,
                       double c1, double c2, double c3,
                       double smalldens, double smalle)

   rdi = n, rsi = s0, rdx = s, rcx = flux
   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
   xmm5 = smalldens, xmm6 = smalle

   s0/s : 6 doubles per cell: dens, velx, vely, velz, etot, eint
   flux : 5 doubles per face: mass, xmom, ymom, zmom, energy
*/

spark_rkupdate:
    testq   %rdi, %rdi
    jle     .Ldone

    /* fac = c3 * dt / dx */
    vmulsd  %xmm0, %xmm4, %xmm7
    vdivsd  %xmm1, %xmm7, %xmm7

    /* loop-invariant broadcasts / scalars */
    vbroadcastsd %xmm2, %ymm8           /* c1  x4  (low lane = scalar c1 ) */
    vbroadcastsd %xmm3, %ymm9           /* c2  x4  (low lane = scalar c2 ) */
    vbroadcastsd %xmm7, %ymm10          /* fac x4  (low lane = scalar fac) */
    vmovapd %xmm5, %xmm11               /* smalldens */
    vmovapd %xmm6, %xmm12               /* smalle    */

    /* xmm13 = 0.5 , built without a memory operand:
       0x3FE0000000000000 = (~0 >> 12) << 52 >> 1 ... do it explicitly:
       all-ones -> logical shift right 54 -> 0x000003FF...; simpler:
       build 1.0 then multiply? Use integer construction instead. */
    vpcmpeqd %xmm13, %xmm13, %xmm13     /* all ones                     */
    vpsrlq  $54, %xmm13, %xmm13          /* 0x00000000000003FF           */
    vpsllq  $53, %xmm13, %xmm13          /* 0x7FE0000000000000           */
    vpsrlq  $1,  %xmm13, %xmm13          /* 0x3FF0000000000000 == 1.0    */
    vxorpd  %xmm14, %xmm14, %xmm14
    vaddsd  %xmm13, %xmm13, %xmm15       /* 2.0 */
    vdivsd  %xmm15, %xmm13, %xmm13       /* 0.5 = 1.0 / 2.0 */

    vxorpd  %xmm14, %xmm14, %xmm14      /* 0.0 : lane-0 mask source */

.Lloop:
    /* ---------- conserved state from s0 ---------- */
    vmovupd (%rsi), %ymm0               /* d0, u0, v0, w0 */
    vbroadcastsd (%rsi), %ymm1          /* d0 x4 */
    vmulpd  %ymm1, %ymm0, %ymm0         /* d0*d0, d0*u0, d0*v0, d0*w0 */
    vblendpd $1, %ymm1, %ymm0, %ymm0    /* lane0 <- d0 */
    vmovsd  32(%rsi), %xmm2             /* E0 */
    vmulsd  %xmm1, %xmm2, %xmm2         /* d0*E0 */

    /* ---------- conserved state from s ---------- */
    vmovupd (%rdx), %ymm3               /* d, u, v, w */
    vbroadcastsd (%rdx), %ymm4          /* d x4 */
    vmulpd  %ymm4, %ymm3, %ymm3
    vblendpd $1, %ymm4, %ymm3, %ymm3    /* lane0 <- d */
    vmovsd  32(%rdx), %xmm5             /* E */
    vmulsd  %xmm4, %xmm5, %xmm5         /* d*E */

    /* ---------- W = c1*U0 + c2*U ---------- */
    vmulpd  %ymm8, %ymm0, %ymm0
    vmulpd  %ymm9, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0         /* mass, xmom, ymom, zmom */

    vmulsd  %xmm8, %xmm2, %xmm2
    vmulsd  %xmm9, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2         /* energy */

    /* ---------- W -= fac * (F[i+1] - F[i]) ---------- */
    vmovupd 40(%rcx), %ymm3             /* right face: mass..zmom */
    vmovupd (%rcx), %ymm4               /* left  face: mass..zmom */
    vsubpd  %ymm4, %ymm3, %ymm3
    vmulpd  %ymm10, %ymm3, %ymm3
    vsubpd  %ymm3, %ymm0, %ymm0

    vmovsd  72(%rcx), %xmm5             /* right face energy */
    vmovsd  32(%rcx), %xmm6             /* left  face energy */
    vsubsd  %xmm6, %xmm5, %xmm5
    vmulsd  %xmm10, %xmm5, %xmm5
    vsubsd  %xmm5, %xmm2, %xmm2         /* energy */

    /* ---------- new density = max(mass, smalldens) ---------- */
    vmaxsd  %xmm11, %xmm0, %xmm1

    /* ---------- velocities = momenta / dnew ---------- */
    vbroadcastsd %xmm1, %ymm3
    vdivpd  %ymm3, %ymm0, %ymm0         /* lane0 garbage; lanes1-3 = u,v,w */

    /* ---------- etot = max(energy/dnew, smalle) ---------- */
    vdivsd  %xmm1, %xmm2, %xmm2
    vmaxsd  %xmm12, %xmm2, %xmm2

    /* ---------- ke = 0.5*(u^2+v^2+w^2) ---------- */
    vblendpd $1, %ymm14, %ymm0, %ymm3   /* [0, u, v, w] */
    vmulpd  %ymm3, %ymm3, %ymm3         /* [0, u^2, v^2, w^2] */
    vextractf128 $1, %ymm3, %xmm4       /* [v^2, w^2] */
    vaddpd  %xmm4, %xmm3, %xmm3         /* [v^2, u^2+w^2] */
    vunpckhpd %xmm3, %xmm3, %xmm4       /* [u^2+w^2, ...] */
    vaddsd  %xmm4, %xmm3, %xmm3         /* u^2+v^2+w^2 */
    vmulsd  %xmm13, %xmm3, %xmm3        /* * 0.5 */

    /* ---------- eint = max(etot - ke, smalle) ---------- */
    vsubsd  %xmm3, %xmm2, %xmm3
    vmaxsd  %xmm12, %xmm3, %xmm3

    /* ---------- store the six values ---------- */
    vextractf128 $1, %ymm0, %xmm4       /* [vely, velz] */
    vmovsd  %xmm1, (%rdx)               /* dens */
    vmovhpd %xmm0, 8(%rdx)              /* velx */
    vmovsd  %xmm4, 16(%rdx)             /* vely */
    vmovhpd %xmm4, 24(%rdx)             /* velz */
    vmovsd  %xmm2, 32(%rdx)             /* etot */
    vmovsd  %xmm3, 40(%rdx)             /* eint */

    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jnz     .Lloop

.Ldone:
    vzeroupper
    ret
    .size spark_rkupdate, .-spark_rkupdate
    .section .note.GNU-stack,"",@progbits
