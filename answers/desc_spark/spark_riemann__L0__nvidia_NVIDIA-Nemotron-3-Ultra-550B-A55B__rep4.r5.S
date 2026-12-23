.section .text
.global spark_riemann
.type spark_riemann, @function

spark_riemann:
    /* Prologue: save callee-saved registers and set up stack frame */
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $480, %rsp                /* allocate 480 bytes for locals */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments */
    movq    %rdi, %rbx                /* n */
    movq    %rsi, %r12                /* qm */
    movq    %rdx, %r13                /* qp */
    movq    %rcx, %r14                /* shock */
    movq    %r8,  %r15                /* hybrid */
    movsd   %xmm0, -8(%rbp)           /* tiny */
    movq    16(%rbp), %r10            /* flux (7th argument on stack) */

    /* Store constant 0.5 */
    movsd   .LC0(%rip), %xmm0
    movsd   %xmm0, -240(%rbp)         /* HALF */

    /* Loop index f = 0 */
    xorq    %rax, %rax

.loop_begin:
    cmpq    %rbx, %rax                /* compare f with n */
    jg      .loop_end                 /* if f > n, exit */

    /* Compute pointers:
       L = qp + 7*f  (each cell 7 doubles = 56 bytes)
       R = qm + 7*(f+1) */
    movq    %rax, %rcx
    imulq   $56, %rcx                 /* f * 56 */
    movq    %r13, %rsi                /* qp */
    addq    %rcx, %rsi                /* L */
    movq    %r12, %rdx                /* qm */
    leaq    1(%rax), %rdi
    imulq   $56, %rdi                 /* (f+1) * 56 */
    addq    %rdi, %rdx                /* R */

    /* Load L state (7 doubles) */
    movsd   (%rsi), %xmm1
    movsd   %xmm1, -16(%rbp)          /* L_DENS */
    movsd   8(%rsi), %xmm2
    movsd   %xmm2, -24(%rbp)          /* L_VELX */
    movsd   16(%rsi), %xmm3
    movsd   %xmm3, -32(%rbp)          /* L_VELY */
    movsd   24(%rsi), %xmm4
    movsd   %xmm4, -40(%rbp)          /* L_VELZ */
    movsd   32(%rsi), %xmm5
    movsd   %xmm5, -48(%rbp)          /* L_PRES */
    movsd   40(%rsi), %xmm6
    movsd   %xmm6, -56(%rbp)          /* L_GAMC */
    movsd   48(%rsi), %xmm7
    movsd   %xmm7, -64(%rbp)          /* L_RHOE */

    /* Load R state */
    movsd   (%rdx), %xmm1
    movsd   %xmm1, -72(%rbp)          /* R_DENS */
    movsd   8(%rdx), %xmm2
    movsd   %xmm2, -80(%rbp)          /* R_VELX */
    movsd   16(%rdx), %xmm3
    movsd   %xmm3, -88(%rbp)          /* R_VELY */
    movsd   24(%rdx), %xmm4
    movsd   %xmm4, -96(%rbp)          /* R_VELZ */
    movsd   32(%rdx), %xmm5
    movsd   %xmm5, -104(%rbp)         /* R_PRES */
    movsd   40(%rdx), %xmm6
    movsd   %xmm6, -112(%rbp)         /* R_GAMC */
    movsd   48(%rdx), %xmm7
    movsd   %xmm7, -120(%rbp)         /* R_RHOE */

    /* Load shock[f] and shock[f+1] */
    movq    %r14, %rcx
    movq    (%rcx,%rax,8), %r8        /* shock[f] */
    movq    8(%rcx,%rax,8), %r9       /* shock[f+1] */
    movq    %r8, -128(%rbp)           /* SHOCK_F */
    movq    %r9, -136(%rbp)           /* SHOCK_F1 */

    /* Tiny check: if any of rL, rR, pL, pR in (0, tiny) -> zero flux */
    movsd   -8(%rbp), %xmm0           /* tiny */

    /* rL */
    movsd   -16(%rbp), %xmm1          /* rL */
    ucomisd %xmm1, %xmm0              /* tiny - rL */
    ja      .check_rR                 /* rL > tiny */
    xorpd   %xmm2, %xmm2              /* zero */
    ucomisd %xmm2, %xmm1              /* rL - 0 */
    ja      .zero_flux                /* rL > 0 */
    jmp     .check_rR                 /* rL <= 0 */

.check_rR:
    /* rR */
    movsd   -72(%rbp), %xmm1          /* rR */
    ucomisd %xmm1, %xmm0              /* tiny - rR */
    ja      .check_pL
    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm1              /* rR - 0 */
    ja      .zero_flux
    jmp     .check_pL

.check_pL:
    /* pL */
    movsd   -48(%rbp), %xmm1          /* pL */
    ucomisd %xmm1, %xmm0              /* tiny - pL */
    ja      .check_pR
    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm1              /* pL - 0 */
    ja      .zero_flux
    jmp     .check_pR

.check_pR:
    /* pR */
    movsd   -104(%rbp), %xmm1         /* pR */
    ucomisd %xmm1, %xmm0              /* tiny - pR */
    ja      .tiny_done
    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm1              /* pR - 0 */
    ja      .zero_flux

.tiny_done:
    /* cL = sqrt(gammaL * pL / rL) */
    movsd   -56(%rbp), %xmm1          /* gammaL */
    mulsd   -48(%rbp), %xmm1          /* gammaL * pL */
    divsd   -16(%rbp), %xmm1          /* / rL */
    sqrtsd  %xmm1, %xmm1
    movsd   %xmm1, -144(%rbp)         /* CL */

    /* cR = sqrt(gammaR * pR / rR) */
    movsd   -112(%rbp), %xmm1         /* gammaR */
    mulsd   -104(%rbp), %xmm1
    divsd   -72(%rbp), %xmm1
    sqrtsd  %xmm1, %xmm1
    movsd   %xmm1, -152(%rbp)         /* CR */

    /* SL = min(uL - cL, uR - cR) */
    movsd   -24(%rbp), %xmm1          /* uL */
    subsd   -144(%rbp), %xmm1         /* uL - cL */
    movsd   -80(%rbp), %xmm2          /* uR */
    subsd   -152(%rbp), %xmm2         /* uR - cR */
    movsd   %xmm1, %xmm3
    minsd   %xmm2, %xmm3
    movsd   %xmm3, -160(%rbp)         /* SL */

    /* SR = max(uL + cL, uR + cR) */
    movsd   -24(%rbp), %xmm1
    addsd   -144(%rbp), %xmm1         /* uL + cL */
    movsd   -80(%rbp), %xmm2
    addsd   -152(%rbp), %xmm2         /* uR + cR */
    movsd   %xmm1, %xmm3
    maxsd   %xmm2, %xmm3
    movsd   %xmm3, -168(%rbp)         /* SR */

    /* u2L = VELX^2 + VELY^2 + VELZ^2 */
    movsd   -24(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   -32(%rbp), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   -40(%rbp), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -176(%rbp)         /* U2L */

    /* u2R */
    movsd   -80(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   -88(%rbp), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   -96(%rbp), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -184(%rbp)         /* U2R */

    /* UL[5] */
    movsd   -16(%rbp), %xmm1
    movsd   %xmm1, -248(%rbp)         /* UL0 */
    mulsd   -24(%rbp), %xmm1
    movsd   %xmm1, -256(%rbp)         /* UL1 */
    movsd   -16(%rbp), %xmm1
    mulsd   -32(%rbp), %xmm1
    movsd   %xmm1, -264(%rbp)         /* UL2 */
    movsd   -16(%rbp), %xmm1
    mulsd   -40(%rbp), %xmm1
    movsd   %xmm1, -272(%rbp)         /* UL3 */
    movsd   -16(%rbp), %xmm1
    mulsd   -176(%rbp), %xmm1
    mulsd   -240(%rbp), %xmm1         /* * 0.5 */
    addsd   -64(%rbp), %xmm1
    movsd   %xmm1, -280(%rbp)         /* UL4 */

    /* UR[5] */
    movsd   -72(%rbp), %xmm1
    movsd   %xmm1, -288(%rbp)         /* UR0 */
    mulsd   -80(%rbp), %xmm1
    movsd   %xmm1, -296(%rbp)         /* UR1 */
    movsd   -72(%rbp), %xmm1
    mulsd   -88(%rbp), %xmm1
    movsd   %xmm1, -304(%rbp)         /* UR2 */
    movsd   -72(%rbp), %xmm1
    mulsd   -96(%rbp), %xmm1
    movsd   %xmm1, -312(%rbp)         /* UR3 */
    movsd   -72(%rbp), %xmm1
    mulsd   -184(%rbp), %xmm1
    mulsd   -240(%rbp), %xmm1
    addsd   -120(%rbp), %xmm1
    movsd   %xmm1, -320(%rbp)         /* UR4 */

    /* FL[5] */
    movsd   -16(%rbp), %xmm1
    mulsd   -24(%rbp), %xmm1
    movsd   %xmm1, -328(%rbp)         /* FL0 */
    mulsd   -24(%rbp), %xmm1
    addsd   -48(%rbp), %xmm1
    movsd   %xmm1, -336(%rbp)         /* FL1 */
    movsd   -328(%rbp), %xmm1
    mulsd   -32(%rbp), %xmm1
    movsd   %xmm1, -344(%rbp)         /* FL2 */
    movsd   -328(%rbp), %xmm1
    mulsd   -40(%rbp), %xmm1
    movsd   %xmm1, -352(%rbp)         /* FL3 */
    movsd   -280(%rbp), %xmm1
    addsd   -48(%rbp), %xmm1
    mulsd   -24(%rbp), %xmm1
    movsd   %xmm1, -360(%rbp)         /* FL4 */

    /* FR[5] */
    movsd   -72(%rbp), %xmm1
    mulsd   -80(%rbp), %xmm1
    movsd   %xmm1, -368(%rbp)         /* FR0 */
    mulsd   -80(%rbp), %xmm1
    addsd   -104(%rbp), %xmm1
    movsd   %xmm1, -376(%rbp)         /* FR1 */
    movsd   -368(%rbp), %xmm1
    mulsd   -88(%rbp), %xmm1
    movsd   %xmm1, -384(%rbp)         /* FR2 */
    movsd   -368(%rbp), %xmm1
    mulsd   -96(%rbp), %xmm1
    movsd   %xmm1, -392(%rbp)         /* FR3 */
    movsd   -320(%rbp), %xmm1
    addsd   -104(%rbp), %xmm1
    mulsd   -80(%rbp), %xmm1
    movsd   %xmm1, -400(%rbp)         /* FR4 */

    /* Hybrid and shock check */
    testq   %r15, %r15                /* hybrid */
    jz      .not_hybrid
    movq    -128(%rbp), %r8
    testq   %r8, %r8
    jnz     .hybrid_shock
    movq    -136(%rbp), %r9
    testq   %r9, %r9
    jz      .not_hybrid

.hybrid_shock:
    /* HLL flux */
    movsd   -160(%rbp), %xmm1         /* SL */
    xorpd   %xmm2, %xmm2
    ucomisd %xmm1, %xmm2              /* 0 - SL */
    ja      .SL_pos                   /* SL > 0 */
    movsd   -168(%rbp), %xmm1         /* SR */
    ucomisd %xmm1, %xmm2              /* 0 - SR */
    jb      .SR_neg                   /* SR < 0 */

    /* SR*FL - SL*FR + SR*SL*(UR-UL) / (SR-SL) */
    movsd   -168(%rbp), %xmm3         /* SR */
    movsd   -160(%rbp), %xmm4         /* SL */
    movsd   %xmm3, %xmm5
    mulsd   %xmm4, %xmm5              /* SR*SL */
    movsd   %xmm3, %xmm6
    subsd   %xmm4, %xmm6              /* SR-SL */

    /* v=0 */
    movsd   -328(%rbp), %xmm1         /* FL0 */
    mulsd   %xmm3, %xmm1
    movsd   -368(%rbp), %xmm2         /* FR0 */
    mulsd   %xmm4, %xmm2
    subsd   %xmm2, %xmm1
    movsd   -288(%rbp), %xmm2         /* UR0 (fixed) */
    subsd   -248(%rbp), %xmm2         /* UR0-UL0 */
    mulsd   %xmm5, %xmm2
    addsd   %xmm2, %xmm1
    divsd   %xmm6, %xmm1
    movsd   %xmm1, -448(%rbp)         /* F0 */

    /* v=1 */
    movsd   -336(%rbp), %xmm1
    mulsd   %xmm3, %xmm1
    movsd   -376(%rbp), %xmm2
    mulsd   %xmm4, %xmm2
    subsd   %xmm2, %xmm1
    movsd   -296(%rbp), %xmm2         /* UR1 */
    subsd   -256(%rbp), %xmm2
    mulsd   %xmm5, %xmm2
    addsd   %xmm2, %xmm1
    divsd   %xmm6, %xmm1
    movsd   %xmm1, -456(%rbp)         /* F1 */

    /* v=2 */
    movsd   -344(%rbp), %xmm1
    mulsd   %xmm3, %xmm1
    movsd   -384(%rbp), %xmm2
    mulsd   %xmm4, %xmm2
    subsd   %xmm2, %xmm1
    movsd   -304(%rbp), %xmm2         /* UR2 */
    subsd   -264(%rbp), %xmm2
    mulsd   %xmm5, %xmm2
    addsd   %xmm2, %xmm1
    divsd   %xmm6, %xmm1
    movsd   %xmm1, -464(%rbp)         /* F2 */

    /* v=3 */
    movsd   -352(%rbp), %xmm1
    mulsd   %xmm3, %xmm1
    movsd   -392(%rbp), %xmm2
    mulsd   %xmm4, %xmm2
    subsd   %xmm2, %xmm1
    movsd   -312(%rbp), %xmm2         /* UR3 */
    subsd   -272(%rbp), %xmm2
    mulsd   %xmm5, %xmm2
    addsd   %xmm2, %xmm1
    divsd   %xmm6, %xmm1
    movsd   %xmm1, -472(%rbp)         /* F3 */

    /* v=4 */
    movsd   -360(%rbp), %xmm1
    mulsd   %xmm3, %xmm1
    movsd   -400(%rbp), %xmm2
    mulsd   %xmm4, %xmm2
    subsd   %xmm2, %xmm1
    movsd   -320(%rbp), %xmm2         /* UR4 */
    subsd   -280(%rbp), %xmm2
    mulsd   %xmm5, %xmm2
    addsd   %xmm2, %xmm1
    divsd   %xmm6, %xmm1
    movsd   %xmm1, -480(%rbp)         /* F4 */
    jmp     .store_flux

.SL_pos:
    /* F = FL */
    movsd   -328(%rbp), %xmm1
    movsd   %xmm1, -448(%rbp)
    movsd   -336(%rbp), %xmm1
    movsd   %xmm1, -456(%rbp)
    movsd   -344(%rbp), %xmm1
    movsd   %xmm1, -464(%rbp)
    movsd   -352(%rbp), %xmm1
    movsd   %xmm1, -472(%rbp)
    movsd   -360(%rbp), %xmm1
    movsd   %xmm1, -480(%rbp)
    jmp     .store_flux

.SR_neg:
    /* F = FR */
    movsd   -368(%rbp), %xmm1
    movsd   %xmm1, -448(%rbp)
    movsd   -376(%rbp), %xmm1
    movsd   %xmm1, -456(%rbp)
    movsd   -384(%rbp), %xmm1
    movsd   %xmm1, -464(%rbp)
    movsd   -392(%rbp), %xmm1
    movsd   %xmm1, -472(%rbp)
    movsd   -400(%rbp), %xmm1
    movsd   %xmm1, -480(%rbp)
    jmp     .store_flux

.not_hybrid:
    /* if (SL >= 0) F = FL */
    movsd   -160(%rbp), %xmm1         /* SL */
    xorpd   %xmm2, %xmm2
    ucomisd %xmm1, %xmm2              /* 0 - SL */
    jbe     .SL_ge_zero               /* SL >= 0 */

    /* Compute qs, nL, nR, dL, dR, ps */
    /* nL = SL - uL */
    movsd   -160(%rbp), %xmm1
    subsd   -24(%rbp), %xmm1
    movsd   %xmm1, -200(%rbp)         /* NL */

    /* nR = SR - uR */
    movsd   -168(%rbp), %xmm1
    subsd   -80(%rbp), %xmm1
    movsd   %xmm1, -208(%rbp)         /* NR */

    /* numerator = rR*uR*nR - rL*uL*nL + pL - pR */
    movsd   -72(%rbp), %xmm1          /* rR */
    mulsd   -80(%rbp), %xmm1          /* rR*uR */
    mulsd   -208(%rbp), %xmm1         /* *nR */
    movsd   -16(%rbp), %xmm2          /* rL */
    mulsd   -24(%rbp), %xmm2          /* rL*uL */
    mulsd   -200(%rbp), %xmm2         /* *nL */
    subsd   %xmm2, %xmm1
    addsd   -48(%rbp), %xmm1          /* +pL */
    subsd   -104(%rbp), %xmm1         /* -pR */

    /* denominator = rR*nR - rL*nL */
    movsd   -72(%rbp), %xmm2
    mulsd   -208(%rbp), %xmm2
    movsd   -16(%rbp), %xmm3
    mulsd   -200(%rbp), %xmm3
    subsd   %xmm3, %xmm2

    divsd   %xmm2, %xmm1
    movsd   %xmm1, -192(%rbp)         /* QS */

    /* dL = SL - qs */
    movsd   -160(%rbp), %xmm1
    subsd   -192(%rbp), %xmm1
    movsd   %xmm1, -216(%rbp)         /* DL */

    /* dR = SR - qs */
    movsd   -168(%rbp), %xmm1
    subsd   -192(%rbp), %xmm1
    movsd   %xmm1, -224(%rbp)         /* DR */

    /* ps = rL * nL * (qs - uL) + pL */
    movsd   -16(%rbp), %xmm1
    mulsd   -200(%rbp), %xmm1
    movsd   -192(%rbp), %xmm2
    subsd   -24(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   -48(%rbp), %xmm1
    movsd   %xmm1, -232(%rbp)         /* PS */

    /* if (qs >= 0) */
    movsd   -192(%rbp), %xmm1
    xorpd   %xmm2, %xmm2
    ucomisd %xmm1, %xmm2              /* 0 - qs */
    jbe     .qs_ge_zero               /* qs >= 0 */

    /* else if (SR >= 0) */
    movsd   -168(%rbp), %xmm1
    ucomisd %xmm1, %xmm2              /* 0 - SR */
    jbe     .SR_ge_zero               /* SR >= 0 */

    /* else F = FR */
    movsd   -368(%rbp), %xmm1
    movsd   %xmm1, -448(%rbp)
    movsd   -376(%rbp), %xmm1
    movsd   %xmm1, -456(%rbp)
    movsd   -384(%rbp), %xmm1
    movsd   %xmm1, -464(%rbp)
    movsd   -392(%rbp), %xmm1
    movsd   %xmm1, -472(%rbp)
    movsd   -400(%rbp), %xmm1
    movsd   %xmm1, -480(%rbp)
    jmp     .store_flux

.qs_ge_zero:
    /* S = SL, U = UL, FF = FL */
    /* US[0] = UL[0] * nL / dL */
    movsd   -248(%rbp), %xmm1
    mulsd   -200(%rbp), %xmm1
    divsd   -216(%rbp), %xmm1
    movsd   %xmm1, -408(%rbp)         /* US0 */
    /* US[1] = US[0] * qs */
    mulsd   -192(%rbp), %xmm1
    movsd   %xmm1, -416(%rbp)         /* US1 */
    /* US[2] = UL[2] * nL / dL */
    movsd   -264(%rbp), %xmm1
    mulsd   -200(%rbp), %xmm1
    divsd   -216(%rbp), %xmm1
    movsd   %xmm1, -424(%rbp)         /* US2 */
    /* US[3] = UL[3] * nL / dL */
    movsd   -272(%rbp), %xmm1
    mulsd   -200(%rbp), %xmm1
    divsd   -216(%rbp), %xmm1
    movsd   %xmm1, -432(%rbp)         /* US3 */
    /* US[4] = UL[4] * nL / dL + (ps*qs - pL*uL) / dL */
    movsd   -280(%rbp), %xmm1
    mulsd   -200(%rbp), %xmm1
    divsd   -216(%rbp), %xmm1
    movsd   -232(%rbp), %xmm2
    mulsd   -192(%rbp), %xmm2
    movsd   -48(%rbp), %xmm3
    mulsd   -24(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    divsd   -216(%rbp), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -440(%rbp)         /* US4 */

    /* F[v] = FF[v] + S*(US[v] - U[v]) */
    movsd   -160(%rbp), %xmm7         /* S = SL */

    /* v=0 */
    movsd   -328(%rbp), %xmm1         /* FL0 */
    movsd   -408(%rbp), %xmm2         /* US0 */
    subsd   -248(%rbp), %xmm2         /* US0-UL0 */
    mulsd   %xmm7, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -448(%rbp)

    /* v=1 */
    movsd   -336(%rbp), %xmm1
    movsd   -416(%rbp), %xmm2
    subsd   -256(%rbp), %xmm2
    mulsd   %xmm7, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -456(%rbp)

    /* v=2 */
    movsd   -344(%rbp), %xmm1
    movsd   -424(%rbp), %xmm2
    subsd   -264(%rbp), %xmm2
    mulsd   %xmm7, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -464(%rbp)

    /* v=3 */
    movsd   -352(%rbp), %xmm1
    movsd   -432(%rbp), %xmm2
    subsd   -272(%rbp), %xmm2
    mulsd   %xmm7, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -472(%rbp)

    /* v=4 */
    movsd   -360(%rbp), %xmm1
    movsd   -440(%rbp), %xmm2
    subsd   -280(%rbp), %xmm2
    mulsd   %xmm7, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -480(%rbp)
    jmp     .store_flux

.SR_ge_zero:
    /* S = SR, U = UR, FF = FR */
    /* US[0] = UR[0] * nR / dR */
    movsd   -288(%rbp), %xmm1
    mulsd   -208(%rbp), %xmm1
    divsd   -224(%rbp), %xmm1
    movsd   %xmm1, -408(%rbp)         /* US0 */
    /* US[1] = US[0] * qs */
    mulsd   -192(%rbp), %xmm1
    movsd   %xmm1, -416(%rbp)         /* US1 */
    /* US[2] = UR[2] * nR / dR */
    movsd   -304(%rbp), %xmm1
    mulsd   -208(%rbp), %xmm1
    divsd   -224(%rbp), %xmm1
    movsd   %xmm1, -424(%rbp)         /* US2 */
    /* US[3] = UR[3] * nR / dR */
    movsd   -312(%rbp), %xmm1
    mulsd   -208(%rbp), %xmm1
    divsd   -224(%rbp), %xmm1
    movsd   %xmm1, -432(%rbp)         /* US3 */
    /* US[4] = UR[4] * nR / dR + (ps*qs - pR*uR) / dR */
    movsd   -320(%rbp), %xmm1
    mulsd   -208(%rbp), %xmm1
    divsd   -224(%rbp), %xmm1
    movsd   -232(%rbp), %xmm2
    mulsd   -192(%rbp), %xmm2
    movsd   -104(%rbp), %xmm3
    mulsd   -80(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    divsd   -224(%rbp), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -440(%rbp)         /* US4 */

    /* F[v] = FF[v] + S*(US[v] - U[v]) */
    movsd   -168(%rbp), %xmm7         /* S = SR */

    /* v=0 */
    movsd   -368(%rbp), %xmm1         /* FR0 */
    movsd   -408(%rbp), %xmm2         /* US0 */
    subsd   -288(%rbp), %xmm2
    mulsd   %xmm7, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -448(%rbp)

    /* v=1 */
    movsd   -376(%rbp), %xmm1
    movsd   -416(%rbp), %xmm2
    subsd   -296(%rbp), %xmm2
    mulsd   %xmm7, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -456(%rbp)

    /* v=2 */
    movsd   -384(%rbp), %xmm1
    movsd   -424(%rbp), %xmm2
    subsd   -304(%rbp), %xmm2
    mulsd   %xmm7, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -464(%rbp)

    /* v=3 */
    movsd   -392(%rbp), %xmm1
    movsd   -432(%rbp), %xmm2
    subsd   -312(%rbp), %xmm2
    mulsd   %xmm7, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -472(%rbp)

    /* v=4 */
    movsd   -400(%rbp), %xmm1
    movsd   -440(%rbp), %xmm2
    subsd   -320(%rbp), %xmm2
    mulsd   %xmm7, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -480(%rbp)
    jmp     .store_flux

.SL_ge_zero:
    /* F = FL */
    movsd   -328(%rbp), %xmm1
    movsd   %xmm1, -448(%rbp)
    movsd   -336(%rbp), %xmm1
    movsd   %xmm1, -456(%rbp)
    movsd   -344(%rbp), %xmm1
    movsd   %xmm1, -464(%rbp)
    movsd   -352(%rbp), %xmm1
    movsd   %xmm1, -472(%rbp)
    movsd   -360(%rbp), %xmm1
    movsd   %xmm1, -480(%rbp)
    jmp     .store_flux

.zero_flux:
    xorpd   %xmm1, %xmm1
    movsd   %xmm1, -448(%rbp)
    movsd   %xmm1, -456(%rbp)
    movsd   %xmm1, -464(%rbp)
    movsd   %xmm1, -472(%rbp)
    movsd   %xmm1, -480(%rbp)

.store_flux:
    /* Store F[0..4] to flux + 5*f */
    movq    %rax, %rcx
    imulq   $40, %rcx                 /* f * 40 (5 doubles) */
    movq    %r10, %rdx                /* flux */
    addq    %rcx, %rdx
    movsd   -448(%rbp), %xmm1
    movsd   %xmm1, (%rdx)
    movsd   -456(%rbp), %xmm1
    movsd   %xmm1, 8(%rdx)
    movsd   -464(%rbp), %xmm1
    movsd   %xmm1, 16(%rdx)
    movsd   -472(%rbp), %xmm1
    movsd   %xmm1, 24(%rdx)
    movsd   -480(%rbp), %xmm1
    movsd   %xmm1, 32(%rdx)

    /* Next face */
    incq    %rax
    jmp     .loop_begin

.loop_end:
    /* Epilogue */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    addq    $480, %rsp
    popq    %rbp
    ret

spark_riemann_end:
.size spark_riemann, spark_riemann_end - spark_riemann

.section .rodata
.align 8
.LC0:
    .long 0x00000000
    .long 0x3FE00000                  /* 0.5 as double */

