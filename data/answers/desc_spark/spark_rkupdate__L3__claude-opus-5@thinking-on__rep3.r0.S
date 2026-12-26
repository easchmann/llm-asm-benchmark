/* call-id: 060042 */
/* void spark_rkupdate(long n, const double *s0, double *s,
                       const double *flux, double dt, double dx,
                       double c1, double c2, double c3,
                       double smalldens, double smalle)

   rdi = n
   rsi = s0
   rdx = s
   rcx = flux
   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
   xmm5 = smalldens, xmm6 = smalle
*/

        .text
        .globl  spark_rkupdate
        .type   spark_rkupdate, @function
        .align  16
spark_rkupdate:
        testq   %rdi, %rdi
        jle     .Ldone

        /* fac = (c3 * dt) / dx */
        vmulsd  %xmm0, %xmm4, %xmm7          /* c3*dt            */
        vdivsd  %xmm1, %xmm7, %xmm7          /* (c3*dt)/dx       */

        /* broadcast / park the constants in the high registers */
        vbroadcastsd %xmm2, %ymm8            /* c1               */
        vbroadcastsd %xmm3, %ymm9             /* c2               */
        vbroadcastsd %xmm7, %ymm10            /* fac              */
        vmovapd %xmm5, %xmm11                 /* smalldens        */
        vmovapd %xmm6, %xmm12                 /* smalle           */
        vbroadcastsd .Lone(%rip),  %ymm13     /* 1.0 x 4          */
        vmovsd       .Lhalf(%rip), %xmm14     /* 0.5              */

        .align  16
.Lloop:
        /* ---- conserved state from s0 : [d0, d0*u0, d0*v0, d0*w0], d0*e0 ---- */
        vbroadcastsd (%rsi), %ymm0            /* d0 x 4                       */
        vmovupd (%rsi), %ymm1                 /* [d0, u0, v0, w0]             */
        vblendpd $1, %ymm13, %ymm1, %ymm1     /* [1 , u0, v0, w0]             */
        vmulpd  %ymm0, %ymm1, %ymm1           /* [d0, d0u0, d0v0, d0w0]       */
        vmulsd  32(%rsi), %xmm0, %xmm2        /* d0*e0                        */

        /* ---- conserved state from s : [d1, d1*u1, d1*v1, d1*w1], d1*e1 ---- */
        vbroadcastsd (%rdx), %ymm3            /* d1 x 4                       */
        vmovupd (%rdx), %ymm4                 /* [d1, u1, v1, w1]             */
        vblendpd $1, %ymm13, %ymm4, %ymm4     /* [1 , u1, v1, w1]             */
        vmulpd  %ymm3, %ymm4, %ymm4           /* [d1, d1u1, d1v1, d1w1]       */
        vmulsd  32(%rdx), %xmm3, %xmm5        /* d1*e1                        */

        /* ---- c1*cons0 + c2*cons1 ---- */
        vmulpd  %ymm8, %ymm1, %ymm1
        vmulpd  %ymm9, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1
        vmulsd  %xmm8, %xmm2, %xmm2
        vmulsd  %xmm9, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2

        /* ---- subtract fac*(flux[i+1] - flux[i]) ---- */
        vmovupd 40(%rcx), %ymm6               /* right face, comps 0..3       */
        vsubpd  (%rcx), %ymm6, %ymm6
        vmovsd  72(%rcx), %xmm7               /* right face, comp 4 (energy)  */
        vsubsd  32(%rcx), %xmm7, %xmm7
        vmulpd  %ymm10, %ymm6, %ymm6
        vmulsd  %xmm10, %xmm7, %xmm7
        vsubpd  %ymm6, %ymm1, %ymm1           /* [mass, mx, my, mz]           */
        vsubsd  %xmm7, %xmm2, %xmm2           /* energy (conserved)           */

        /* ---- new density, velocities ---- */
        vmaxsd  %xmm11, %xmm1, %xmm0          /* dens = max(mass, smalldens)  */
        vbroadcastsd %xmm0, %ymm3             /* dens x 4                     */
        vdivpd  %ymm3, %ymm1, %ymm1           /* [*, u, v, w]                 */

        /* ---- new total energy per mass ---- */
        vdivsd  %xmm0, %xmm2, %xmm2
        vmaxsd  %xmm12, %xmm2, %xmm2          /* etot = max(e/dens, smalle)   */

        /* ---- kinetic energy = 0.5*(u*u+v*v+w*w) ---- */
        vxorpd  %xmm4, %xmm4, %xmm4
        vblendpd $1, %ymm4, %ymm1, %ymm5      /* [0, u, v, w]                 */
        vmulpd  %ymm5, %ymm5, %ymm5           /* [0, u2, v2, w2]              */
        vextractf128 $1, %ymm5, %xmm6         /* [v2, w2]                     */
        vaddpd  %xmm6, %xmm5, %xmm5           /* [v2, u2+w2]                  */
        vhaddpd %xmm5, %xmm5, %xmm5           /* u2+v2+w2                     */
        vmulsd  %xmm14, %xmm5, %xmm5          /* 0.5*|v|^2                    */
        vsubsd  %xmm5, %xmm2, %xmm5           /* etot - 0.5*|v|^2             */
        vmaxsd  %xmm12, %xmm5, %xmm5          /* eint                         */

        /* ---- store the six values ---- */
        vblendpd $1, %ymm3, %ymm1, %ymm1      /* [dens, u, v, w]              */
        vmovupd %ymm1, (%rdx)
        vmovsd  %xmm2, 32(%rdx)
        vmovsd  %xmm5, 40(%rdx)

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
        .align  8
.Lone:  .double 1.0
.Lhalf: .double 0.5

        .section .note.GNU-stack,"",@progbits
