    .text
    .p2align 4
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function

/*
 * void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
 *                     double dt, double dx, double c1, double c2, double c3,
 *                     double smalldens, double smalle);
 *
 * Register usage (System V):
 *   rdi = n                (used as countdown)
 *   rsi = s0  pointer      (advances by 48 per cell)
 *   rdx = s   pointer      (advances by 48 per cell)
 *   rcx = flux pointer     (advances by 40 per cell)
 *   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3
 *   xmm5 = smalldens, xmm6 = smalle
 *
 * Per cell the state layout is 6 doubles:
 *   [rho, ux, uy, uz, q(total energy/mass), e(internal energy/mass)]
 * flux layout is 5 doubles per face:
 *   [mass, x-mom, y-mom, z-mom, energy]
 */

spark_rkupdate:
    subq    $32, %rsp

    /* spill scalar constants */
    vmovsd  %xmm5, 0(%rsp)                  /* smalldens            */
    vmovsd  %xmm6, 8(%rsp)                  /* smalle               */
    movabsq $0x3fe0000000000000, %rax       /* 0.5                  */
    movq    %rax, 16(%rsp)

    testq   %rdi, %rdi
    jle     .Ldone

    /* loop invariants: ymm12 = c2*4, ymm13 = c1*4, ymm14 = theta*4,
     *                  ymm15 = dx*4, ymm9 = zeros                        */
    vmulsd      %xmm4, %xmm0, %xmm14        /* theta = c3 * dt        */
    vbroadcastsd %xmm14, %ymm14
    vbroadcastsd %xmm1, %ymm15
    vbroadcastsd %xmm2, %ymm13
    vbroadcastsd %xmm3, %ymm12
    vxorpd      %ymm9, %ymm9, %ymm9

.Lloop:
    /* ---------- loads ---------- */
    vmovupd (%rsi), %ymm0                   /* A0 = [rho0, u0x, u0y, u0z] */
    vmovsd  32(%rsi), %xmm10                /* q0 = s0[6i+4]          */
    vmovupd (%rdx), %ymm1                   /* As = [rhos, usx, usy, usz] */
    vmovsd  32(%rdx), %xmm11                /* qs = s[6i+4]           */
    vmovupd (%rcx), %ymm2                   /* F^- = (mass, xm, ym, zm) */
    vmovupd 40(%rcx), %ymm3                 /* F^+                    */
    vmovsd  72(%rcx), %xmm8                 /* F^+_e                  */
    vsubsd  32(%rcx), %xmm8, %xmm8          /* F^+_e - F^-_e          */

    /* ---------- U^0 = (rho0, rho0*u0, rho0*q0) ---------- */
    vbroadcastsd %xmm0, %ymm4               /* rho0 broadcast         */
    vmulsd  %xmm0, %xmm10, %xmm10           /* rho0*q0                */
    vmulpd  %ymm0, %ymm4, %ymm5             /* [rho0^2, rho0*u0]      */
    vblendpd $1, %ymm0, %ymm5, %ymm5        /* fix lane 0 -> rho0     */

    /* ---------- U^s = (rhos, rhos*us, rhos*qs) ---------- */
    vbroadcastsd %xmm1, %ymm4               /* rhos broadcast         */
    vmulsd  %xmm1, %xmm11, %xmm11           /* rhos*qs                */
    vmulpd  %ymm1, %ymm4, %ymm6
    vblendpd $1, %ymm1, %ymm6, %ymm6

    /* ---------- DF = (F^+ - F^-)/dx ---------- */
    vsubpd  %ymm2, %ymm3, %ymm7
    vdivpd  %ymm15, %ymm7, %ymm7            /* DF for mass, momenta   */
    vdivsd  %xmm15, %xmm8, %xmm8            /* DF for energy          */

    /* ---------- E~ = a*E0 + b*Es - theta*DF_E ---------- */
    vmulsd  %xmm13, %xmm10, %xmm10          /* a * U0_E               */
    vmulsd  %xmm12, %xmm11, %xmm11          /* b * Us_E               */
    vaddsd  %xmm11, %xmm10, %xmm10
    vmulsd  %xmm14, %xmm8, %xmm8            /* theta * DF_E           */
    vsubsd  %xmm8, %xmm10, %xmm10           /* E~ = (a U0 + b Us) - theta DF */

    /* ---------- (rho~, m~) = a*U0 + b*Us - theta*DF ---------- */
    vmulpd  %ymm13, %ymm5, %ymm5            /* a * U0_4               */
    vmulpd  %ymm12, %ymm6, %ymm6            /* b * Us_4               */
    vaddpd  %ymm6, %ymm5, %ymm5
    vmulpd  %ymm14, %ymm7, %ymm7            /* theta * DF_4           */
    vsubpd  %ymm7, %ymm5, %ymm5             /* U_4 = [rhot, m~]       */

    /* ---------- rho+ and u+ = m~/rho+ ---------- */
    vmaxsd  0(%rsp), %xmm5, %xmm0           /* rho+ = max(rhot, smalldens) */
    vbroadcastsd %xmm0, %ymm6               /* rho+ broadcast         */
    vdivpd  %ymm6, %ymm5, %ymm5             /* [junk, ux+, uy+, uz+]  */

    /* ---------- q+ = max(smalle, E~/rho+) ---------- */
    vdivsd  %xmm0, %xmm10, %xmm10
    vmaxsd  8(%rsp), %xmm10, %xmm10

    /* ---------- k+ = 0.5*|u+|^2 ---------- */
    vblendpd $1, %ymm9, %ymm5, %ymm7        /* [0, ux, uy, uz]        */
    vmulpd  %ymm7, %ymm7, %ymm7             /* [0, ux2, uy2, uz2]     */
    vhaddpd %ymm7, %ymm7, %ymm7             /* [ux2, ux2, uy2+uz2, ..]*/
    vextractf128 $1, %ymm7, %xmm8           /* [uy2+uz2, uy2+uz2]     */
    vaddsd  %xmm8, %xmm7, %xmm11            /* |u|^2                  */
    vmulsd  16(%rsp), %xmm11, %xmm11        /* k+ = 0.5*|u|^2         */

    /* ---------- e+ = max(smalle, q+ - k+) ---------- */
    vsubsd  %xmm11, %xmm10, %xmm11
    vmaxsd  8(%rsp), %xmm11, %xmm11

    /* ---------- store (rho+, u+, q+, e+) ---------- */
    vblendpd $1, %ymm6, %ymm5, %ymm5        /* lane 0 = rho+          */
    vmovupd %ymm5, (%rdx)                    /* rho+, ux+, uy+, uz+    */
    vunpcklpd %xmm11, %xmm10, %xmm10         /* [q+, e+]               */
    vmovupd %xmm10, 32(%rdx)

    /* ---------- step to next cell ---------- */
    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jnz     .Lloop

.Ldone:
    vzeroupper
    addq    $32, %rsp
    ret

    .size   spark_rkupdate, .-spark_rkupdate
    .section .note.GNU-stack,"",@progbits
