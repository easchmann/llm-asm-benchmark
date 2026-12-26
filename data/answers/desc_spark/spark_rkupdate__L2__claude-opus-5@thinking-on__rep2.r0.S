/* spark_rkupdate: Runge-Kutta stage update, x86-64 (AVX/AVX2), System V ABI
 *
 * void spark_rkupdate(long n,            %rdi
 *                     const double *s0,  %rsi
 *                     double *s,         %rdx
 *                     const double *flux,%rcx
 *                     double dt,         %xmm0
 *                     double dx,         %xmm1
 *                     double c1,         %xmm2
 *                     double c2,         %xmm3
 *                     double c3,         %xmm4
 *                     double smalldens,  %xmm5
 *                     double smalle)     %xmm6
 *
 * s0/s layout per cell (6 doubles): rho, vx, vy, vz, q(total e/mass), e(int e/mass)
 * flux layout per face (5 doubles): mass, mx, my, mz, energy
 */

    .section .rodata
    .align 8
.LC_half:
    .quad   0x3fe0000000000000      /* 0.5 */

    .text
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function
spark_rkupdate:
    .cfi_startproc
    testq   %rdi, %rdi
    jle     .Lret

    /* ---- loop invariant constants ---- */
    vmulsd  %xmm0, %xmm4, %xmm4         /* theta = c3*dt                   */
    vbroadcastsd %xmm2, %ymm8           /* a = c1   (4 lanes)              */
    vbroadcastsd %xmm3, %ymm9           /* b = c2   (4 lanes)              */
    vbroadcastsd %xmm4, %ymm10          /* theta    (4 lanes)              */
    vbroadcastsd %xmm1, %ymm11          /* dx       (4 lanes)              */
    vmovapd %xmm5, %xmm12               /* smalldens                       */
    vmovapd %xmm6, %xmm13               /* smalle                          */
    vmovsd  .LC_half(%rip), %xmm14      /* 0.5                             */

    .align  16
.Lloop:
    /* ---------- U^0 = (rho0, rho0*u0, rho0*q0) ---------- */
    vbroadcastsd (%rsi), %ymm1          /* rho0 x4                         */
    vmovupd (%rsi), %ymm0               /* rho0, vx0, vy0, vz0             */
    vmulpd  %ymm1, %ymm0, %ymm0         /* ., rho0*vx0, rho0*vy0, rho0*vz0 */
    vblendpd $1, %ymm1, %ymm0, %ymm0    /* lane0 <- rho0                   */
    vmulsd  32(%rsi), %xmm1, %xmm1      /* E0 = rho0*q0                    */

    /* ---------- U^s = (rhos, rhos*us, rhos*qs) ---------- */
    vbroadcastsd (%rdx), %ymm3          /* rhos x4                         */
    vmovupd (%rdx), %ymm2               /* rhos, vxs, vys, vzs             */
    vmulpd  %ymm3, %ymm2, %ymm2
    vblendpd $1, %ymm3, %ymm2, %ymm2    /* lane0 <- rhos                   */
    vmulsd  32(%rdx), %xmm3, %xmm3      /* Es = rhos*qs                    */

    /* ---------- -DF = (F^- - F^+)/dx ---------- */
    vmovupd (%rcx), %ymm4               /* F^-[0..3]                       */
    vsubpd  40(%rcx), %ymm4, %ymm4      /* F^- - F^+                       */
    vdivpd  %ymm11, %ymm4, %ymm4        /* /dx                             */
    vmovsd  32(%rcx), %xmm5             /* F^-[4]                          */
    vsubsd  72(%rcx), %xmm5, %xmm5      /* F^-[4] - F^+[4]                 */
    vdivsd  %xmm11, %xmm5, %xmm5        /* /dx                             */

    /* ---------- U = a*U^0 + b*U^s + theta*(-DF) ---------- */
    vmulpd  %ymm8,  %ymm0, %ymm0
    vmulpd  %ymm9,  %ymm2, %ymm2
    vaddpd  %ymm2,  %ymm0, %ymm0
    vmulpd  %ymm10, %ymm4, %ymm4
    vaddpd  %ymm4,  %ymm0, %ymm0        /* (rho~, mx~, my~, mz~)           */

    vmulsd  %xmm8,  %xmm1, %xmm1
    vmulsd  %xmm9,  %xmm3, %xmm3
    vaddsd  %xmm3,  %xmm1, %xmm1
    vmulsd  %xmm10, %xmm5, %xmm5
    vaddsd  %xmm5,  %xmm1, %xmm1        /* E~                              */

    /* ---------- primitives ---------- */
    vmaxsd  %xmm12, %xmm0, %xmm6        /* rho+ = max(rho~, smalldens)     */
    vbroadcastsd %xmm6, %ymm7           /* rho+ x4                         */
    vdivpd  %ymm7,  %ymm0, %ymm0        /* lanes 1..3 = u+ = m~/rho+       */
    vdivsd  %xmm6,  %xmm1, %xmm1        /* E~/rho+                         */
    vmaxsd  %xmm13, %xmm1, %xmm1        /* q+ = max(smalle, E~/rho+)       */

    vextractf128 $1, %ymm0, %xmm7       /* [uy+, uz+]                      */
    vunpckhpd %xmm0, %xmm0, %xmm5       /* ux+                             */

    vmovsd  %xmm6, (%rdx)               /* rho+                            */
    vmovsd  %xmm5, 8(%rdx)              /* ux+                             */
    vmovupd %xmm7, 16(%rdx)             /* uy+, uz+                        */
    vmovsd  %xmm1, 32(%rdx)             /* q+                              */

    /* ---------- k+ = 0.5*|u+|^2 ,  e+ = max(smalle, q+ - k+) ---------- */
    vmulsd  %xmm5, %xmm5, %xmm5         /* ux^2                            */
    vmulsd  %xmm7, %xmm7, %xmm4         /* uy^2                            */
    vaddsd  %xmm4, %xmm5, %xmm5
    vunpckhpd %xmm7, %xmm7, %xmm7       /* uz+                             */
    vmulsd  %xmm7, %xmm7, %xmm7         /* uz^2                            */
    vaddsd  %xmm7, %xmm5, %xmm5         /* |u+|^2                          */
    vmulsd  %xmm14, %xmm5, %xmm5        /* k+                              */
    vsubsd  %xmm5, %xmm1, %xmm4         /* q+ - k+                         */
    vmaxsd  %xmm13, %xmm4, %xmm4        /* e+                              */
    vmovsd  %xmm4, 40(%rdx)

    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jne     .Lloop

.Lret:
    vzeroupper
    ret
    .cfi_endproc
    .size   spark_rkupdate, .-spark_rkupdate

    .section .note.GNU-stack,"",@progbits
