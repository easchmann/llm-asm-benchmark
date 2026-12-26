/*
 * spark_riemann implementation in x86-64 assembly (AT&T syntax)
 * Uses SSE2/AVX scalar instructions (no AVX-512)
 */
.section .text
.global spark_riemann
.type spark_riemann, @function

spark_riemann:
    /* Prologue: save callee-saved registers and set up stack frame */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $320, %rsp            /* 320 bytes for temporaries and arrays */

    /* Save arguments */
    movq    %rdi, %rbx            /* n */
    movq    %rsi, %r12            /* qm */
    movq    %rdx, %r13            /* qp */
    movq    %rcx, %r14            /* shock */
    movq    %r8,  %r15            /* hybrid */
    movsd   %xmm0, (%rsp)         /* tiny (stored at rsp+0) */
    movq    56(%rbp), %r9         /* flux (7th argument on stack) */

    /* Loop index f in %r10, start at 0 */
    xorq    %r10, %r10

.loop:
    cmpq    %rbx, %r10
    jg      .endloop

    /* Compute addresses:
     * L = qp + 56*f
     * R = qm + 56*(f+1)
     * F = flux + 40*f
     */
    leaq    (,%r10,7), %r11       /* r11 = 7*f */
    leaq    (%r13,%r11,8), %rax   /* L = qp + 56*f */
    leaq    56(%r12,%r11,8), %rcx /* R = qm + 56*(f+1) */
    leaq    (,%r10,5), %r8        /* r8 = 5*f */
    leaq    (%r9,%r8,8), %rdx     /* F = flux + 40*f */

    /* Load left state L (7 doubles) */
    movsd   (%rax),       %xmm1   /* rL  = DENS */
    movsd   8(%rax),      %xmm2   /* uL  = VELX */
    movsd   16(%rax),     %xmm3   /* vL  = VELY */
    movsd   24(%rax),     %xmm4   /* wL  = VELZ */
    movsd   32(%rax),     %xmm5   /* pL  = PRES */
    movsd   40(%rax),     %xmm6   /* gamL = GAMC */
    movsd   48(%rax),     %xmm7   /* rhoeL = RHOE */

    /* Load right state R (7 doubles) */
    movsd   (%rcx),       %xmm8   /* rR  = DENS */
    movsd   8(%rcx),      %xmm9   /* uR  = VELX */
    movsd   16(%rcx),     %xmm10  /* vR  = VELY */
    movsd   24(%rcx),     %xmm11  /* wR  = VELZ */
    movsd   32(%rcx),     %xmm12  /* pR  = PRES */
    movsd   40(%rcx),     %xmm13  /* gamR = GAMC */
    movsd   48(%rcx),     %xmm14  /* rhoeR = RHOE */

    /* Tiny check: if any density or pressure positive but < tiny -> zero flux */
    movsd   (%rsp), %xmm0         /* tiny */
    xorpd   %xmm15, %xmm15        /* zero */

    /* rL check */
    ucomisd %xmm0, %xmm1
    ja      .check_rL_pos
    jmp     .check_rR
.check_rL_pos:
    ucomisd %xmm15, %xmm1
    ja      .tiny_fail
.check_rR:
    ucomisd %xmm0, %xmm8
    ja      .check_rR_pos
    jmp     .check_pL
.check_rR_pos:
    ucomisd %xmm15, %xmm8
    ja      .tiny_fail
.check_pL:
    ucomisd %xmm0, %xmm5
    ja      .check_pL_pos
    jmp     .check_pR
.check_pL_pos:
    ucomisd %xmm15, %xmm5
    ja      .tiny_fail
.check_pR:
    ucomisd %xmm0, %xmm12
    ja      .check_pR_pos
    jmp     .compute_c
.check_pR_pos:
    ucomisd %xmm15, %xmm12
    ja      .tiny_fail

.tiny_ok:
    jmp     .compute_c

.tiny_fail:
    /* Zero out flux components */
    movq    $0, (%rdx)
    movq    $0, 8(%rdx)
    movq    $0, 16(%rdx)
    movq    $0, 24(%rdx)
    movq    $0, 32(%rdx)
    incq    %r10
    jmp     .loop

.compute_c:
    /* cL = sqrt(gamL * pL / rL) */
    mulsd   %xmm5, %xmm6
    divsd   %xmm1, %xmm6
    sqrtsd  %xmm6, %xmm6          /* cL in xmm6 */

    /* cR = sqrt(gamR * pR / rR) */
    mulsd   %xmm12, %xmm13
    divsd   %xmm8, %xmm13
    sqrtsd  %xmm13, %xmm13        /* cR in xmm13 */

    /* SL = min(uL - cL, uR - cR) */
    movsd   %xmm2, %xmm0          /* uL */
    subsd   %xmm6, %xmm0          /* uL - cL */
    movsd   %xmm9, %xmm1          /* uR */
    subsd   %xmm13, %xmm1         /* uR - cR */
    ucomisd %xmm1, %xmm0
    jbe     .sl_done
    movsd   %xmm1, %xmm0
.sl_done:
    movsd   %xmm0, 8(%rsp)        /* store SL */

    /* SR = max(uL + cL, uR + cR) */
    movsd   %xmm2, %xmm1          /* uL */
    addsd   %xmm6, %xmm1          /* uL + cL */
    movsd   %xmm9, %xmm2          /* uR */
    addsd   %xmm13, %xmm2         /* uR + cR */
    ucomisd %xmm2, %xmm1
    jae     .sr_done
    movsd   %xmm2, %xmm1
.sr_done:
    movsd   %xmm1, 16(%rsp)       /* store SR */
    movsd   %xmm6, 24(%rsp)       /* store cL */
    movsd   %xmm13, 32(%rsp)      /* store cR */

    /* u2L = uL^2 + vL^2 + wL^2 */
    mulsd   %xmm2, %xmm2          /* uL^2 */
    mulsd   %xmm3, %xmm3          /* vL^2 */
    mulsd   %xmm4, %xmm4          /* wL^2 */
    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2          /* xmm2 = u2L */
    movsd   %xmm2, 40(%rsp)       /* store u2L */

    /* u2R = uR^2 + vR^2 + wR^2 */
    mulsd   %xmm9, %xmm9
    mulsd   %xmm10, %xmm10
    mulsd   %xmm11, %xmm11
    addsd   %xmm10, %xmm9
    addsd   %xmm11, %xmm9         /* xmm9 = u2R */
    movsd   %xmm9, 48(%rsp)       /* store u2R */

    /* Compute UL[5] at rsp+56 */
    movsd   %xmm1, 56(%rsp)                   /* UL[0] = rL */
    movsd   %xmm1, %xmm0; mulsd %xmm2, %xmm0; movsd %xmm0, 64(%rsp)   /* UL[1] = rL*uL */
    movsd   %xmm1, %xmm0; mulsd %xmm3, %xmm0; movsd %xmm0, 72(%rsp)   /* UL[2] = rL*vL */
    movsd   %xmm1, %xmm0; mulsd %xmm4, %xmm0; movsd %xmm0, 80(%rsp)   /* UL[3] = rL*wL */
    movsd   40(%rsp), %xmm0; mulsd %xmm1, %xmm0; mulsd .LC0(%rip), %xmm0; addsd %xmm7, %xmm0; movsd %xmm0, 88(%rsp) /* UL[4] */

    /* Compute UR[5] at rsp+96 */
    movsd   %xmm8, 96(%rsp)                   /* UR[0] = rR */
    movsd   %xmm8, %xmm0; mulsd %xmm9, %xmm0; movsd %xmm0, 104(%rsp)  /* UR[1] = rR*uR */
    movsd   %xmm8, %xmm0; mulsd %xmm10, %xmm0; movsd %xmm0, 112(%rsp) /* UR[2] = rR*vR */
    movsd   %xmm8, %xmm0; mulsd %xmm11, %xmm0; movsd %xmm0, 120(%rsp) /* UR[3] = rR*wR */
    movsd   48(%rsp), %xmm0; mulsd %xmm8, %xmm0; mulsd .LC0(%rip), %xmm0; addsd %xmm14, %xmm0; movsd %xmm0, 128(%rsp) /* UR[4] */

    /* Compute FL[5] at rsp+136 */
    movsd   64(%rsp), %xmm0; movsd %xmm0, 136(%rsp)                    /* FL[0] = rL*uL */
    movsd   64(%rsp), %xmm0; mulsd %xmm2, %xmm0; addsd %xmm5, %xmm0; movsd %xmm0, 144(%rsp) /* FL[1] */
    movsd   64(%rsp), %xmm0; mulsd %xmm3, %xmm0; movsd %xmm0, 152(%rsp) /* FL[2] */
    movsd   64(%rsp), %xmm0; mulsd %xmm4, %xmm0; movsd %xmm0, 160(%rsp) /* FL[3] */
    movsd   88(%rsp), %xmm0; addsd %xmm5, %xmm0; mulsd %xmm2, %xmm0; movsd %xmm0, 168(%rsp) /* FL[4] */

    /* Compute FR[5] at rsp+176 */
    movsd   104(%rsp), %xmm0; movsd %xmm0, 176(%rsp)                   /* FR[0] = rR*uR */
    movsd   104(%rsp), %xmm0; mulsd %xmm9, %xmm0; addsd %xmm12, %xmm0; movsd %xmm0, 184(%rsp) /* FR[1] */
    movsd   176(%rsp), %xmm0; mulsd %xmm10, %xmm0; movsd %xmm0, 192(%rsp) /* FR[2] */
    movsd   176(%rsp), %xmm0; mulsd %xmm11, %xmm0; movsd %xmm0, 200(%rsp) /* FR[3] */
    movsd   128(%rsp), %xmm0; addsd %xmm12, %xmm0; mulsd %xmm9, %xmm0; movsd %xmm0, 208(%rsp) /* FR[4] */

    /* Hybrid condition: if (hybrid && (shock[f] || shock[f+1])) */
    testq   %r15, %r15
    jz      .not_hybrid
    movq    (%r14,%r10,8), %rax
    testq   %rax, %rax
    jnz     .hybrid_case
    movq    8(%r14,%r10,8), %rax
    testq   %rax, %rax
    jz      .not_hybrid

.hybrid_case:
    /* Load SL, SR */
    movsd   8(%rsp), %xmm0        /* SL */
    ucomisd %xmm15, %xmm0
    ja      .hybrid_SL_pos        /* SL > 0 */
    movsd   16(%rsp), %xmm0       /* SR */
    ucomisd %xmm0, %xmm15
    jb      .hybrid_SR_neg        /* SR < 0 */

    /* Hybrid else: F = (SR*FL - SL*FR + SR*SL*(UR - UL)) / (SR - SL) */
    movsd   16(%rsp), %xmm3       /* SR */
    movsd   8(%rsp),  %xmm4       /* SL */
    movsd   %xmm3, %xmm5
    subsd   %xmm4, %xmm5          /* denom = SR - SL */
    mulsd   %xmm4, %xmm3          /* xmm3 = SR*SL */

    /* Component 0 */
    movsd   136(%rsp), %xmm0; mulsd 16(%rsp), %xmm0
    movsd   176(%rsp), %xmm1; mulsd 8(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   96(%rsp), %xmm1; subsd 56(%rsp), %xmm1
    mulsd   %xmm3, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm5, %xmm0
    movsd   %xmm0, (%rdx)

    /* Component 1 */
    movsd   144(%rsp), %xmm0; mulsd 16(%rsp), %xmm0
    movsd   184(%rsp), %xmm1; mulsd 8(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   104(%rsp), %xmm1; subsd 64(%rsp), %xmm1
    mulsd   %xmm3, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm5, %xmm0
    movsd   %xmm0, 8(%rdx)

    /* Component 2 */
    movsd   152(%rsp), %xmm0; mulsd 16(%rsp), %xmm0
    movsd   192(%rsp), %xmm1; mulsd 8(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   112(%rsp), %xmm1; subsd 72(%rsp), %xmm1
    mulsd   %xmm3, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm5, %xmm0
    movsd   %xmm0, 16(%rdx)

    /* Component 3 */
    movsd   160(%rsp), %xmm0; mulsd 16(%rsp), %xmm0
    movsd   200(%rsp), %xmm1; mulsd 8(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   120(%rsp), %xmm1; subsd 80(%rsp), %xmm1
    mulsd   %xmm3, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm5, %xmm0
    movsd   %xmm0, 24(%rdx)

    /* Component 4 */
    movsd   168(%rsp), %xmm0; mulsd 16(%rsp), %xmm0
    movsd   208(%rsp), %xmm1; mulsd 8(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   128(%rsp), %xmm1; subsd 88(%rsp), %xmm1
    mulsd   %xmm3, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm5, %xmm0
    movsd   %xmm0, 32(%rdx)
    jmp     .next_face

.hybrid_SL_pos:
    /* F = FL */
    movsd   136(%rsp), %xmm0; movsd %xmm0, (%rdx)
    movsd   144(%rsp), %xmm0; movsd %xmm0, 8(%rdx)
    movsd   152(%rsp), %xmm0; movsd %xmm0, 16(%rdx)
    movsd   160(%rsp), %xmm0; movsd %xmm0, 24(%rdx)
    movsd   168(%rsp), %xmm0; movsd %xmm0, 32(%rdx)
    jmp     .next_face

.hybrid_SR_neg:
    /* F = FR */
    movsd   176(%rsp), %xmm0; movsd %xmm0, (%rdx)
    movsd   184(%rsp), %xmm0; movsd %xmm0, 8(%rdx)
    movsd   192(%rsp), %xmm0; movsd %xmm0, 16(%rdx)
    movsd   200(%rsp), %xmm0; movsd %xmm0, 24(%rdx)
    movsd   208(%rsp), %xmm0; movsd %xmm0, 32(%rdx)
    jmp     .next_face

.not_hybrid:
    /* If SL >= 0: F = FL */
    movsd   8(%rsp), %xmm0        /* SL */
    ucomisd %xmm15, %xmm0
    jae     .SL_ge_zero

    /* Else: complex flux calculation */
    /* Compute SR - uR and SL - uL */
    movsd   16(%rsp), %xmm0; subsd %xmm9, %xmm0; movsd %xmm0, 256(%rsp)  /* tmp_SR_uR */
    movsd   8(%rsp), %xmm0; subsd %xmm2, %xmm0; movsd %xmm0, 264(%rsp)   /* tmp_SL_uL */

    /* Numerator: rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR */
    movsd   104(%rsp), %xmm0; mulsd 256(%rsp), %xmm0
    movsd   64(%rsp), %xmm1; mulsd 264(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    addsd   %xmm5, %xmm0
    subsd   %xmm12, %xmm0
    movsd   %xmm0, 272(%rsp)      /* tmp_num */

    /* Denominator: rR*(SR-uR) - rL*(SL-uL) */
    movsd   %xmm8, %xmm0; mulsd 256(%rsp), %xmm0
    movsd   56(%rsp), %xmm1; mulsd 264(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, 280(%rsp)      /* tmp_den */

    /* qs = num / den */
    divsd   280(%rsp), %xmm0
    movsd   %xmm0, 288(%rsp)      /* tmp_qs */

    /* nL = SL - uL (already in 264(%rsp)) */
    /* dL = SL - qs */
    movsd   8(%rsp), %xmm0; subsd 288(%rsp), %xmm0; movsd %xmm0, 312(%rsp) /* tmp_dL */

    /* nR = SR - uR (already in 256(%rsp)) */
    movsd   256(%rsp), %xmm0; movsd %xmm0, 304(%rsp)  /* tmp_nR */

    /* ps = rL * nL * (qs - uL) + pL */
    movsd   288(%rsp), %xmm0; subsd %xmm2, %xmm0       /* qs - uL */
    mulsd   264(%rsp), %xmm0
    mulsd   56(%rsp), %xmm0
    addsd   %xmm5, %xmm0
    movsd   %xmm0, 296(%rsp)      /* tmp_ps */

    /* Branch on qs and SR */
    ucomisd %xmm15, 288(%rsp)
    jae     .qs_ge_zero
    ucomisd %xmm15, 16(%rsp)
    jae     .SR_ge_zero
    jmp     .flux_FR

.qs_ge_zero:
    /* S = SL, U = UL, FF = FL */
    /* Reload uL, uR from memory */
    movsd   8(%rax), %xmm2        /* uL */
    movsd   8(%rcx), %xmm9        /* uR */

    movsd   8(%rsp), %xmm0        /* S = SL */
    movsd   264(%rsp), %xmm1      /* nL */
    movsd   312(%rsp), %xmm2      /* dL */
    movsd   288(%rsp), %xmm3      /* qs */
    movsd   296(%rsp), %xmm4      /* ps */

    /* US[0] = UL[0] * nL / dL */
    movsd   56(%rsp), %xmm5; mulsd %xmm1, %xmm5; divsd %xmm2, %xmm5; movsd %xmm5, 216(%rsp)
    /* US[1] = US[0] * qs */
    mulsd   %xmm3, %xmm5; movsd %xmm5, 224(%rsp)
    /* US[2] = UL[2] * nL / dL */
    movsd   72(%rsp), %xmm5; mulsd %xmm1, %xmm5; divsd %xmm2, %xmm5; movsd %xmm5, 232(%rsp)
    /* US[3] = UL[3] * nL / dL */
    movsd   80(%rsp), %xmm5; mulsd %xmm1, %xmm5; divsd %xmm2, %xmm5; movsd %xmm5, 240(%rsp)
    /* US[4] = UL[4] * nL / dL + (ps*qs - pL*uL) / dL */
    movsd   88(%rsp), %xmm5; mulsd %xmm1, %xmm5; divsd %xmm2, %xmm5
    movsd   %xmm4, %xmm6; mulsd %xmm3, %xmm6          /* ps*qs */
    movsd   8(%rax), %xmm7; mulsd %xmm5, %xmm7? Wait, pL is in xmm5? We overwrote xmm5. Let's reload pL.
    /* pL is at 32(%rax) */
    movsd   32(%rax), %xmm7       /* pL */
    movsd   8(%rax), %xmm8        /* uL */
    mulsd   %xmm8, %xmm7          /* pL*uL */
    subsd   %xmm7, %xmm6          /* ps*qs - pL*uL */
    divsd   %xmm2, %xmm6          /* / dL */
    addsd   %xmm6, %xmm5
    movsd   %xmm5, 248(%rsp)

    /* F = FF + S*(US - U) */
    movsd   8(%rsp), %xmm0        /* S = SL */
    /* v=0 */
    movsd   136(%rsp), %xmm1; movsd 216(%rsp), %xmm2; subsd 56(%rsp), %xmm2; mulsd %xmm0, %xmm2; addsd %xmm1, %xmm2; movsd %xmm2, (%rdx)
    /* v=1 */
    movsd   144(%rsp), %xmm1; movsd 224(%rsp), %xmm2; subsd 64(%rsp), %xmm2; mulsd %xmm0, %xmm2; addsd %xmm1, %xmm2; movsd %xmm2, 8(%rdx)
    /* v=2 */
    movsd   152(%rsp), %xmm1; movsd 232(%rsp), %xmm2; subsd 72(%rsp), %xmm2; mulsd %xmm0, %xmm2; addsd %xmm1, %xmm2; movsd %xmm2, 16(%rdx)
    /* v=3 */
    movsd   160(%rsp), %xmm1; movsd 240(%rsp), %xmm2; subsd 80(%rsp), %xmm2; mulsd %xmm0, %xmm2; addsd %xmm1, %xmm2; movsd %xmm2, 24(%rdx)
    /* v=4 */
    movsd   168(%rsp), %xmm1; movsd 248(%rsp), %xmm2; subsd 88(%rsp), %xmm2; mulsd %xmm0, %xmm2; addsd %xmm1, %xmm2; movsd %xmm2, 32(%rdx)
    jmp     .next_face

.SR_ge_zero:
    /* S = SR, U = UR, FF = FR */
    movsd   16(%rsp), %xmm0       /* S = SR */
    movsd   304(%rsp), %xmm1      /* nR */
    movsd   16(%rsp), %xmm2; subsd 288(%rsp), %xmm2  /* dR = SR - qs */
    movsd   288(%rsp), %xmm3      /* qs */
    movsd   296(%rsp), %xmm4      /* ps */
    movsd   32(%rcx), %xmm5       /* pR */
    movsd   8(%rcx), %xmm6        /* uR */

    /* US[0] = UR[0] * nR / dR */
    movsd   96(%rsp), %xmm7; mulsd %xmm1, %xmm7; divsd %xmm2, %xmm7; movsd %xmm7, 216(%rsp)
    /* US[1] = US[0] * qs */
    mulsd   %xmm3, %xmm7; movsd %xmm7, 224(%rsp)
    /* US[2] = UR[2] * nR / dR */
    movsd   112(%rsp), %xmm7; mulsd %xmm1, %xmm7; divsd %xmm2, %xmm7; movsd %xmm7, 232(%rsp)
    /* US[3] = UR[3] * nR / dR */
    movsd   120(%rsp), %xmm7; mulsd %xmm1, %xmm7; divsd %xmm2, %xmm7; movsd %xmm7, 240(%rsp)
    /* US[4] = UR[4] * nR / dR + (ps*qs - pR*uR) / dR */
    movsd   128(%rsp), %xmm7; mulsd %xmm1, %xmm7; divsd %xmm2, %xmm7
    movsd   %xmm4, %xmm8; mulsd %xmm3, %xmm8          /* ps*qs */
    mulsd   %xmm6, %xmm5          /* pR*uR */
    subsd   %xmm5, %xmm8
    divsd   %xmm2, %xmm8
    addsd   %xmm8, %xmm7
    movsd   %xmm7, 248(%rsp)

    /* F = FF + S*(US - U) */
    movsd   16(%rsp), %xmm0       /* S = SR */
    /* v=0 */
    movsd   176(%rsp), %xmm1; movsd 216(%rsp), %xmm2; subsd 96(%rsp), %xmm2; mulsd %xmm0, %xmm2; addsd %xmm1, %xmm2; movsd %xmm2, (%rdx)
    /* v=1 */
    movsd   184(%rsp), %xmm1; movsd 224(%rsp), %xmm2; subsd 104(%rsp), %xmm2; mulsd %xmm0, %xmm2; addsd %xmm1, %xmm2; movsd %xmm2, 8(%rdx)
    /* v=2 */
    movsd   192(%rsp), %xmm1; movsd 232(%rsp), %xmm2; subsd 112(%rsp), %xmm2; mulsd %xmm0, %xmm2; addsd %xmm1, %xmm2; movsd %xmm2, 16(%rdx)
    /* v=3 */
    movsd   200(%rsp), %xmm1; movsd 240(%rsp), %xmm2; subsd 120(%rsp), %xmm2; mulsd %xmm0, %xmm2; addsd %xmm1, %xmm2; movsd %xmm2, 24(%rdx)
    /* v=4 */
    movsd   208(%rsp), %xmm1; movsd 248(%rsp), %xmm2; subsd 128(%rsp), %xmm2; mulsd %xmm0, %xmm2; addsd %xmm1, %xmm2; movsd %xmm2, 32(%rdx)
    jmp     .next_face

.flux_FR:
    /* F = FR */
    movsd   176(%rsp), %xmm0; movsd %xmm0, (%rdx)
    movsd   184(%rsp), %xmm0; movsd %xmm0, 8(%rdx)
    movsd   192(%rsp), %xmm0; movsd %xmm0, 16(%rdx)
    movsd   200(%rsp), %xmm0; movsd %xmm0, 24(%rdx)
    movsd   208(%rsp), %xmm0; movsd %xmm0, 32(%rdx)
    jmp     .next_face

.SL_ge_zero:
    /* F = FL */
    movsd   136(%rsp), %xmm0; movsd %xmm0, (%rdx)
    movsd   144(%rsp), %xmm0; movsd %xmm0, 8(%rdx)
    movsd   152(%rsp), %xmm0; movsd %xmm0, 16(%rdx)
    movsd   160(%rsp), %xmm0; movsd %xmm0, 24(%rdx)
    movsd   168(%rsp), %xmm0; movsd %xmm0, 32(%rdx)
    jmp     .next_face

.next_face:
    incq    %r10
    jmp     .loop

.endloop:
    /* Epilogue */
    addq    $320, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.align 8
.LC0:
    .long 0x00000000
    .long 0x3FE00000          /* 0.5 as double */

.size spark_riemann, .-spark_riemann
