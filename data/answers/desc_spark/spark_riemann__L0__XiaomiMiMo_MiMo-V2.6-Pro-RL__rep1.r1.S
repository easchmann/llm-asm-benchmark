        .text
        .globl  spark_riemann
        .type   spark_riemann, @function
        .p2align 4

/*
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny,
 *                    double *flux);
 *
 *   rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid,
 *   xmm0 = tiny, r9 = flux
 *
 * scratch frame (all below the saved registers, which live at
 *   -40(%rbp)..-8(%rbp)):
 *   UL[0..4] -96..-64   UR[0..4] -144..-112
 *   FL[0..4] -192..-160 FR[0..4] -240..-208
 *   US[0..4] -288..-256
 *   SL -296  SR -304  qs -312  nL -320  dL -328  nR -336  dR -344  ps -352
 */
spark_riemann:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $360, %rsp

        movq    %rdx, %r12              /* r12 = qp + 7*f      -> L */
        leaq    56(%rsi), %r13          /* r13 = qm + 7*(f+1)  -> R */
        movq    %rcx, %r15              /* r15 = &shock[f]          */
        movq    %r9, %r14               /* r14 = &flux[5*f]         */
        leaq    1(%rdi), %rbx           /* faces = n+1              */
        movsd   %xmm0, %xmm15           /* xmm15 = tiny             */
        pxor    %xmm14, %xmm14          /* xmm14 = 0.0              */

.Lface:
        /* ---- zero flux if any of rL,pL,rR,pR lies in (0, tiny) ---- */
        movsd   0(%r12), %xmm0
        ucomisd %xmm15, %xmm0
        jae     .Ltc1
        ucomisd %xmm14, %xmm0
        ja      .Lzero
.Ltc1:
        movsd   32(%r12), %xmm0
        ucomisd %xmm15, %xmm0
        jae     .Ltc2
        ucomisd %xmm14, %xmm0
        ja      .Lzero
.Ltc2:
        movsd   0(%r13), %xmm0
        ucomisd %xmm15, %xmm0
        jae     .Ltc3
        ucomisd %xmm14, %xmm0
        ja      .Lzero
.Ltc3:
        movsd   32(%r13), %xmm0
        ucomisd %xmm15, %xmm0
        jae     .Ltc4
        ucomisd %xmm14, %xmm0
        ja      .Lzero
.Ltc4:
        /* ---- sound speeds and signal speed bounds ---- */
        movsd   40(%r12), %xmm0         /* gL */
        mulsd   32(%r12), %xmm0
        divsd   0(%r12), %xmm0
        sqrtsd  %xmm0, %xmm0            /* cL */
        movsd   40(%r13), %xmm1         /* gR */
        mulsd   32(%r13), %xmm1
        divsd   0(%r13), %xmm1
        sqrtsd  %xmm1, %xmm1            /* cR */

        movsd   8(%r12), %xmm2          /* uL */
        movsd   8(%r13), %xmm3          /* uR */
        movapd  %xmm2, %xmm4
        subsd   %xmm0, %xmm4            /* uL - cL */
        movapd  %xmm3, %xmm5
        subsd   %xmm1, %xmm5            /* uR - cR */
        minsd   %xmm5, %xmm4            /* SL */
        movsd   %xmm4, -296(%rbp)
        movapd  %xmm2, %xmm6
        addsd   %xmm0, %xmm6            /* uL + cL */
        movapd  %xmm3, %xmm7
        addsd   %xmm1, %xmm7            /* uR + cR */
        maxsd   %xmm7, %xmm6            /* SR */
        movsd   %xmm6, -304(%rbp)

        /* ---- UL, FL from the left state ---- */
        movsd   0(%r12), %xmm8          /* rL */
        movsd   8(%r12), %xmm9          /* uL */
        movsd   16(%r12), %xmm10        /* vL */
        movsd   24(%r12), %xmm11        /* wL */
        movsd   32(%r12), %xmm12        /* pL */

        movsd   %xmm8, -96(%rbp)        /* UL[0] = rL */
        movapd  %xmm8, %xmm0
        mulsd   %xmm9, %xmm0
        movsd   %xmm0, -88(%rbp)        /* UL[1] = rL*uL */
        movapd  %xmm8, %xmm1
        mulsd   %xmm10, %xmm1
        movsd   %xmm1, -80(%rbp)        /* UL[2] = rL*vL */
        movapd  %xmm8, %xmm2
        mulsd   %xmm11, %xmm2
        movsd   %xmm2, -72(%rbp)        /* UL[3] = rL*wL */

        movapd  %xmm9, %xmm3
        mulsd   %xmm3, %xmm3            /* uL*uL */
        movapd  %xmm10, %xmm4
        mulsd   %xmm4, %xmm4            /* vL*vL */
        addsd   %xmm4, %xmm3
        movapd  %xmm11, %xmm5
        mulsd   %xmm5, %xmm5            /* wL*wL */
        addsd   %xmm5, %xmm3            /* u2L */

        movapd  %xmm8, %xmm6
        mulsd   .LC0(%rip), %xmm6       /* 0.5*rL */
        mulsd   %xmm3, %xmm6            /* 0.5*rL*u2L */
        addsd   48(%r12), %xmm6         /* + L[RHOE] */
        movsd   %xmm6, -64(%rbp)        /* UL[4] */

        movapd  %xmm8, %xmm7
        mulsd   %xmm9, %xmm7            /* rL*uL */
        movsd   %xmm7, -192(%rbp)       /* FL[0] */
        movapd  %xmm7, %xmm0
        mulsd   %xmm9, %xmm0
        addsd   %xmm12, %xmm0           /* FL[0]*uL + pL */
        movsd   %xmm0, -184(%rbp)       /* FL[1] */
        movapd  %xmm7, %xmm1
        mulsd   %xmm10, %xmm1
        movsd   %xmm1, -176(%rbp)       /* FL[2] */
        movapd  %xmm7, %xmm2
        mulsd   %xmm11, %xmm2
        movsd   %xmm2, -168(%rbp)       /* FL[3] */
        movapd  %xmm6, %xmm3            /* UL[4] */
        addsd   %xmm12, %xmm3           /* UL[4] + pL */
        mulsd   %xmm9, %xmm3
        movsd   %xmm3, -160(%rbp)       /* FL[4] */

        /* ---- UR, FR from the right state ---- */
        movsd   0(%r13), %xmm8          /* rR */
        movsd   8(%r13), %xmm9          /* uR */
        movsd   16(%r13), %xmm10        /* vR */
        movsd   24(%r13), %xmm11        /* wR */
        movsd   32(%r13), %xmm12        /* pR */

        movsd   %xmm8, -144(%rbp)       /* UR[0] = rR */
        movapd  %xmm8, %xmm0
        mulsd   %xmm9, %xmm0
        movsd   %xmm0, -136(%rbp)       /* UR[1] = rR*uR */
        movapd  %xmm8, %xmm1
        mulsd   %xmm10, %xmm1
        movsd   %xmm1, -128(%rbp)       /* UR[2] = rR*vR */
        movapd  %xmm8, %xmm2
        mulsd   %xmm11, %xmm2
        movsd   %xmm2, -120(%rbp)       /* UR[3] = rR*wR */

        movapd  %xmm9, %xmm3
        mulsd   %xmm3, %xmm3
        movapd  %xmm10, %xmm4
        mulsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm3
        movapd  %xmm11, %xmm5
        mulsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm3            /* u2R */

        movapd  %xmm8, %xmm6
        mulsd   .LC0(%rip), %xmm6
        mulsd   %xmm3, %xmm6
        addsd   48(%r13), %xmm6
        movsd   %xmm6, -112(%rbp)       /* UR[4] */

        movapd  %xmm8, %xmm7
        mulsd   %xmm9, %xmm7            /* rR*uR */
        movsd   %xmm7, -240(%rbp)       /* FR[0] */
        movapd  %xmm7, %xmm0
        mulsd   %xmm9, %xmm0
        addsd   %xmm12, %xmm0
        movsd   %xmm0, -232(%rbp)       /* FR[1] */
        movapd  %xmm7, %xmm1
        mulsd   %xmm10, %xmm1
        movsd   %xmm1, -224(%rbp)       /* FR[2] */
        movapd  %xmm7, %xmm2
        mulsd   %xmm11, %xmm2
        movsd   %xmm2, -216(%rbp)       /* FR[3] */
        movapd  %xmm6, %xmm3
        addsd   %xmm12, %xmm3
        mulsd   %xmm9, %xmm3
        movsd   %xmm3, -208(%rbp)       /* FR[4] */

        /* ---- hybrid / shock dispatch ---- */
        testq   %r8, %r8
        jz      .Lnohyb
        movq    (%r15), %rax
        orq     8(%r15), %rax
        jnz     .Lhybrid

.Lnohyb:
        movsd   -296(%rbp), %xmm0       /* SL */
        ucomisd %xmm14, %xmm0
        jae     .LsetFL                 /* SL >= 0 -> F = FL */

        /* ---- qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR)
              / (rR*(SR-uR) - rL*(SL-uL)) ---- */
        movsd   -304(%rbp), %xmm0       /* SR */
        subsd   8(%r13), %xmm0          /* SR - uR */
        movsd   0(%r13), %xmm1
        mulsd   8(%r13), %xmm1          /* rR*uR */
        mulsd   %xmm0, %xmm1
        movsd   -296(%rbp), %xmm2       /* SL */
        subsd   8(%r12), %xmm2          /* SL - uL */
        movsd   0(%r12), %xmm3
        mulsd   8(%r12), %xmm3          /* rL*uL */
        mulsd   %xmm2, %xmm3
        subsd   %xmm3, %xmm1
        addsd   32(%r12), %xmm1         /* + pL */
        subsd   32(%r13), %xmm1         /* - pR */

        movapd  %xmm0, %xmm4
        mulsd   0(%r13), %xmm4          /* rR*(SR-uR) */
        movapd  %xmm2, %xmm5
        mulsd   0(%r12), %xmm5          /* rL*(SL-uL) */
        subsd   %xmm5, %xmm4
        divsd   %xmm4, %xmm1            /* qs */
        movsd   %xmm1, -312(%rbp)

        /* ---- nL, dL, nR, dR, ps ---- */
        movsd   -296(%rbp), %xmm2
        movsd   -304(%rbp), %xmm3
        movapd  %xmm2, %xmm4
        subsd   8(%r12), %xmm4          /* nL = SL - uL */
        movsd   %xmm4, -320(%rbp)
        movapd  %xmm2, %xmm5
        subsd   %xmm1, %xmm5            /* dL = SL - qs */
        movsd   %xmm5, -328(%rbp)
        movapd  %xmm3, %xmm6
        subsd   8(%r13), %xmm6          /* nR = SR - uR */
        movsd   %xmm6, -336(%rbp)
        movapd  %xmm3, %xmm7
        subsd   %xmm1, %xmm7            /* dR = SR - qs */
        movsd   %xmm7, -344(%rbp)

        movapd  %xmm4, %xmm8
        mulsd   0(%r12), %xmm8          /* rL*nL */
        movapd  %xmm1, %xmm9
        subsd   8(%r12), %xmm9          /* qs - uL */
        mulsd   %xmm9, %xmm8
        addsd   32(%r12), %xmm8         /* ps = rL*nL*(qs-uL) + pL */
        movsd   %xmm8, -352(%rbp)

        ucomisd %xmm14, %xmm1           /* qs ? 0 */
        jae     .Lstar_left
        movsd   -304(%rbp), %xmm0       /* SR */
        ucomisd %xmm14, %xmm0
        jae     .Lstar_right
        jmp     .LsetFR

/* ---- star state built from the left data ---- */
.Lstar_left:
        movsd   -296(%rbp), %xmm12      /* S  = SL */
        movsd   -328(%rbp), %xmm13      /* d  = dL */

        movsd   -96(%rbp), %xmm0        /* UL[0] */
        mulsd   -320(%rbp), %xmm0
        divsd   %xmm13, %xmm0
        movsd   %xmm0, -288(%rbp)       /* US[0] */
        mulsd   -312(%rbp), %xmm0       /* US[0]*qs */
        movsd   %xmm0, -280(%rbp)       /* US[1] */

        movsd   -80(%rbp), %xmm0        /* UL[2] */
        mulsd   -320(%rbp), %xmm0
        divsd   %xmm13, %xmm0
        movsd   %xmm0, -272(%rbp)       /* US[2] */

        movsd   -72(%rbp), %xmm0        /* UL[3] */
        mulsd   -320(%rbp), %xmm0
        divsd   %xmm13, %xmm0
        movsd   %xmm0, -264(%rbp)       /* US[3] */

        movsd   -64(%rbp), %xmm0        /* UL[4] */
        mulsd   -320(%rbp), %xmm0
        divsd   %xmm13, %xmm0           /* UL[4]*nL/dL */
        movsd   -352(%rbp), %xmm1       /* ps */
        mulsd   -312(%rbp), %xmm1       /* ps*qs */
        movsd   32(%r12), %xmm2         /* pL */
        mulsd   8(%r12), %xmm2          /* pL*uL */
        subsd   %xmm2, %xmm1
        divsd   %xmm13, %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, -256(%rbp)       /* US[4] */
        jmp     .Lcompose_left

/* ---- star state built from the right data ---- */
.Lstar_right:
        movsd   -304(%rbp), %xmm12      /* S  = SR */
        movsd   -344(%rbp), %xmm13      /* d  = dR */

        movsd   -144(%rbp), %xmm0       /* UR[0] */
        mulsd   -336(%rbp), %xmm0
        divsd   %xmm13, %xmm0
        movsd   %xmm0, -288(%rbp)       /* US[0] */
        mulsd   -312(%rbp), %xmm0
        movsd   %xmm0, -280(%rbp)       /* US[1] */

        movsd   -128(%rbp), %xmm0       /* UR[2] */
        mulsd   -336(%rbp), %xmm0
        divsd   %xmm13, %xmm0
        movsd   %xmm0, -272(%rbp)       /* US[2] */

        movsd   -120(%rbp), %xmm0       /* UR[3] */
        mulsd   -336(%rbp), %xmm0
        divsd   %xmm13, %xmm0
        movsd   %xmm0, -264(%rbp)       /* US[3] */

        movsd   -112(%rbp), %xmm0       /* UR[4] */
        mulsd   -336(%rbp), %xmm0
        divsd   %xmm13, %xmm0
        movsd   -352(%rbp), %xmm1       /* ps */
        mulsd   -312(%rbp), %xmm1       /* ps*qs */
        movsd   32(%r13), %xmm2         /* pR */
        mulsd   8(%r13), %xmm2          /* pR*uR */
        subsd   %xmm2, %xmm1
        divsd   %xmm13, %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, -256(%rbp)       /* US[4] */
        /* fall through to the right composition */

/* F = FR + S*(US - UR) */
.Lcompose_right:
        movsd   -288(%rbp), %xmm0
        subsd   -144(%rbp), %xmm0
        mulsd   %xmm12, %xmm0
        addsd   -240(%rbp), %xmm0
        movsd   %xmm0, 0(%r14)

        movsd   -280(%rbp), %xmm0
        subsd   -136(%rbp), %xmm0
        mulsd   %xmm12, %xmm0
        addsd   -232(%rbp), %xmm0
        movsd   %xmm0, 8(%r14)

        movsd   -272(%rbp), %xmm0
        subsd   -128(%rbp), %xmm0
        mulsd   %xmm12, %xmm0
        addsd   -224(%rbp), %xmm0
        movsd   %xmm0, 16(%r14)

        movsd   -264(%rbp), %xmm0
        subsd   -120(%rbp), %xmm0
        mulsd   %xmm12, %xmm0
        addsd   -216(%rbp), %xmm0
        movsd   %xmm0, 24(%r14)

        movsd   -256(%rbp), %xmm0
        subsd   -112(%rbp), %xmm0
        mulsd   %xmm12, %xmm0
        addsd   -208(%rbp), %xmm0
        movsd   %xmm0, 32(%r14)
        jmp     .Lnext

/* F = FL + S*(US - UL) */
.Lcompose_left:
        movsd   -288(%rbp), %xmm0
        subsd   -96(%rbp), %xmm0
        mulsd   %xmm12, %xmm0
        addsd   -192(%rbp), %xmm0
        movsd   %xmm0, 0(%r14)

        movsd   -280(%rbp), %xmm0
        subsd   -88(%rbp), %xmm0
        mulsd   %xmm12, %xmm0
        addsd   -184(%rbp), %xmm0
        movsd   %xmm0, 8(%r14)

        movsd   -272(%rbp), %xmm0
        subsd   -80(%rbp), %xmm0
        mulsd   %xmm12, %xmm0
        addsd   -176(%rbp), %xmm0
        movsd   %xmm0, 16(%r14)

        movsd   -264(%rbp), %xmm0
        subsd   -72(%rbp), %xmm0
        mulsd   %xmm12, %xmm0
        addsd   -168(%rbp), %xmm0
        movsd   %xmm0, 24(%r14)

        movsd   -256(%rbp), %xmm0
        subsd   -64(%rbp), %xmm0
        mulsd   %xmm12, %xmm0
        addsd   -160(%rbp), %xmm0
        movsd   %xmm0, 32(%r14)
        jmp     .Lnext

/* ---- HLL-style merge used on flagged (shocking) faces ---- */
.Lhybrid:
        movsd   -296(%rbp), %xmm0       /* SL */
        ucomisd %xmm14, %xmm0
        ja      .LsetFL                 /* SL > 0 */
        movsd   -304(%rbp), %xmm0       /* SR */
        ucomisd %xmm14, %xmm0
        jp      .Lhll                   /* unordered -> HLL */
        jb      .LsetFR                 /* SR < 0 */

.Lhll:
        movsd   -304(%rbp), %xmm8       /* SR */
        movsd   -296(%rbp), %xmm9       /* SL */
        movapd  %xmm8, %xmm10
        subsd   %xmm9, %xmm10           /* SR - SL */
        movapd  %xmm8, %xmm11
        mulsd   %xmm9, %xmm11           /* SR * SL */

        /* v = 0 */
        movsd   -192(%rbp), %xmm0
        mulsd   %xmm8, %xmm0
        movsd   -240(%rbp), %xmm1
        mulsd   %xmm9, %xmm1
        subsd   %xmm1, %xmm0
        movsd   -144(%rbp), %xmm2
        subsd   -96(%rbp), %xmm2
        mulsd   %xmm11, %xmm2
        addsd   %xmm2, %xmm0
        divsd   %xmm10, %xmm0
        movsd   %xmm0, 0(%r14)

        /* v = 1 */
        movsd   -184(%rbp), %xmm0
        mulsd   %xmm8, %xmm0
        movsd   -232(%rbp), %xmm1
        mulsd   %xmm9, %xmm1
        subsd   %xmm1, %xmm0
        movsd   -136(%rbp), %xmm2
        subsd   -88(%rbp), %xmm2
        mulsd   %xmm11, %xmm2
        addsd   %xmm2, %xmm0
        divsd   %xmm10, %xmm0
        movsd   %xmm0, 8(%r14)

        /* v = 2 */
        movsd   -176(%rbp), %xmm0
        mulsd   %xmm8, %xmm0
        movsd   -224(%rbp), %xmm1
        mulsd   %xmm9, %xmm1
        subsd   %xmm1, %xmm0
        movsd   -128(%rbp), %xmm2
        subsd   -80(%rbp), %xmm2
        mulsd   %xmm11, %xmm2
        addsd   %xmm2, %xmm0
        divsd   %xmm10, %xmm0
        movsd   %xmm0, 16(%r14)

        /* v = 3 */
        movsd   -168(%rbp), %xmm0
        mulsd   %xmm8, %xmm0
        movsd   -216(%rbp), %xmm1
        mulsd   %xmm9, %xmm1
        subsd   %xmm1, %xmm0
        movsd   -120(%rbp), %xmm2
        subsd   -72(%rbp), %xmm2
        mulsd   %xmm11, %xmm2
        addsd   %xmm2, %xmm0
        divsd   %xmm10, %xmm0
        movsd   %xmm0, 24(%r14)

        /* v = 4 */
        movsd   -160(%rbp), %xmm0
        mulsd   %xmm8, %xmm0
        movsd   -208(%rbp), %xmm1
        mulsd   %xmm9, %xmm1
        subsd   %xmm1, %xmm0
        movsd   -112(%rbp), %xmm2
        subsd   -64(%rbp), %xmm2
        mulsd   %xmm11, %xmm2
        addsd   %xmm2, %xmm0
        divsd   %xmm10, %xmm0
        movsd   %xmm0, 32(%r14)
        jmp     .Lnext

/* ---- plain copies of FL or FR ---- */
.LsetFL:
        movsd   -192(%rbp), %xmm0
        movsd   %xmm0, 0(%r14)
        movsd   -184(%rbp), %xmm0
        movsd   %xmm0, 8(%r14)
        movsd   -176(%rbp), %xmm0
        movsd   %xmm0, 16(%r14)
        movsd   -168(%rbp), %xmm0
        movsd   %xmm0, 24(%r14)
        movsd   -160(%rbp), %xmm0
        movsd   %xmm0, 32(%r14)
        jmp     .Lnext

.LsetFR:
        movsd   -240(%rbp), %xmm0
        movsd   %xmm0, 0(%r14)
        movsd   -232(%rbp), %xmm0
        movsd   %xmm0, 8(%r14)
        movsd   -224(%rbp), %xmm0
        movsd   %xmm0, 16(%r14)
        movsd   -216(%rbp), %xmm0
        movsd   %xmm0, 24(%r14)
        movsd   -208(%rbp), %xmm0
        movsd   %xmm0, 32(%r14)
        jmp     .Lnext

/* ---- zero flux for near-vacuum faces ---- */
.Lzero:
        movsd   %xmm14, 0(%r14)
        movsd   %xmm14, 8(%r14)
        movsd   %xmm14, 16(%r14)
        movsd   %xmm14, 24(%r14)
        movsd   %xmm14, 32(%r14)

.Lnext:
        addq    $56, %r12
        addq    $56, %r13
        addq    $40, %r14
        addq    $8, %r15
        decq    %rbx
        jnz     .Lface

        addq    $360, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   spark_riemann, .-spark_riemann

        .section .rodata
        .align 8
.LC0:
        .double 0.5

        .section .note.GNU-stack,"",@progbits
