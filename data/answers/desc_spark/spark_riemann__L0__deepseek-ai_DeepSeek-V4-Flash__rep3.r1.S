    .text
    .globl spark_riemann

/* spark_riemann: */
/*   rdi = n (long) */
/*   rsi = qm (const double*) */
/*   rdx = qp (const double*) */
/*   rcx = shock (const long*) */
/*   r8  = hybrid (long) */
/*   xmm0 = tiny (double) */
/*   r9  = flux (double*) */

spark_riemann:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $160, %rsp
    movq    %rdi, -8(%rbp)      /* n */
    movq    %rsi, -16(%rbp)     /* qm */
    movq    %rdx, -24(%rbp)     /* qp */
    movq    %rcx, -32(%rbp)     /* shock */
    movq    %r8, -40(%rbp)      /* hybrid */
    movsd   %xmm0, -48(%rbp)    /* tiny */
    movq    %r9, -56(%rbp)      /* flux */
    movq    $0, -64(%rbp)       /* f = 0 */

.Lloop_f:
    movq    -64(%rbp), %rax
    cmpq    -8(%rbp), %rax
    jg      .Lend_loop_f

    /* compute L = qp + 7*f, R = qm + 7*(f+1) */
    movq    -64(%rbp), %rax
    imulq   $7, %rax, %rax
    leaq    (,%rax,8), %rcx
    movq    -24(%rbp), %rdx
    addq    %rcx, %rdx          /* qp + 56*f */
    movq    %rdx, -72(%rbp)     /* L */

    movq    -64(%rbp), %rax
    incq    %rax
    imulq   $7, %rax, %rax
    leaq    (,%rax,8), %rcx
    movq    -16(%rbp), %rdx
    addq    %rcx, %rdx          /* qm + 56*(f+1) */
    movq    %rdx, -80(%rbp)     /* R */

    /* extract L and R values */
    movq    -72(%rbp), %rax
    movsd   0(%rax), %xmm1         /* rL */
    movsd   8(%rax), %xmm2         /* uL */
    movsd   32(%rax), %xmm3        /* pL */
    movq    -80(%rbp), %rdx
    movsd   0(%rdx), %xmm4         /* rR */
    movsd   8(%rdx), %xmm5         /* uR */
    movsd   32(%rdx), %xmm6        /* pR */

    /* check tiny conditions */
    movsd   -48(%rbp), %xmm7
    ucomisd %xmm7, %xmm1
    jb      .Ltoosmall
    ucomisd %xmm7, %xmm4
    jb      .Ltoosmall
    ucomisd %xmm7, %xmm3
    jb      .Ltoosmall
    ucomisd %xmm7, %xmm6
    jb      .Ltoosmall
    jmp     .Lnot_toosmall

.Ltoosmall:
    /* set F to zero */
    movq    -56(%rbp), %rdi
    movq    -64(%rbp), %rax
    imulq   $40, %rax, %rax
    addq    %rax, %rdi
    xorps   %xmm0, %xmm0
    movups  %xmm0, (%rdi)
    movups  %xmm0, 16(%rdi)
    movl    $0, 32(%rdi)
    jmp     .Lcontinue_loop

.Lnot_toosmall:
    /* compute cL and cR */
    movq    -72(%rbp), %rax
    movsd   40(%rax), %xmm0        /* gamma L */
    mulsd   %xmm3, %xmm0
    divsd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm7           /* cL */
    movq    -80(%rbp), %rdx
    movsd   40(%rdx), %xmm8        /* gamma R */
    mulsd   %xmm6, %xmm8
    divsd   %xmm4, %xmm8
    sqrtsd  %xmm8, %xmm9           /* cR */

    /* compute SL and SR */
    movapd  %xmm2, %xmm10
    subsd   %xmm7, %xmm10          /* uL - cL */
    movapd  %xmm5, %xmm11
    subsd   %xmm9, %xmm11          /* uR - cR */
    minsd   %xmm10, %xmm11
    movsd   %xmm11, -88(%rbp)      /* SL */

    movapd  %xmm2, %xmm10
    addsd   %xmm7, %xmm10          /* uL + cL */
    movapd  %xmm5, %xmm11
    addsd   %xmm9, %xmm11          /* uR + cR */
    maxsd   %xmm10, %xmm11
    movsd   %xmm11, -96(%rbp)      /* SR */

    /* compute u2L, u2R */
    movq    -72(%rbp), %rax
    movsd   8(%rax), %xmm10
    mulsd   %xmm10, %xmm10
    movsd   16(%rax), %xmm11
    mulsd   %xmm11, %xmm11
    addsd   %xmm10, %xmm11
    movsd   24(%rax), %xmm10
    mulsd   %xmm10, %xmm10
    addsd   %xmm11, %xmm10         /* u2L */
    movsd   %xmm10, -104(%rbp)

    movq    -80(%rbp), %rax
    movsd   8(%rax), %xmm10
    mulsd   %xmm10, %xmm10
    movsd   16(%rax), %xmm11
    mulsd   %xmm11, %xmm11
    addsd   %xmm10, %xmm11
    movsd   24(%rax), %xmm10
    mulsd   %xmm10, %xmm10
    addsd   %xmm11, %xmm10
    movsd   %xmm10, -112(%rbp)

    /* UL[0..4] */
    movq    -72(%rbp), %rax
    movsd   %xmm1, -120(%rbp)      /* UL[0] */
    movsd   %xmm1, %xmm11
    mulsd   %xmm2, %xmm11
    movsd   %xmm11, -112(%rbp)     /* UL[1] */
    movsd   %xmm1, %xmm11
    mulsd   16(%rax), %xmm11
    movsd   %xmm11, -104(%rbp)     /* UL[2] */
    movsd   %xmm1, %xmm11
    mulsd   24(%rax), %xmm11
    movsd   %xmm11, -96(%rbp)      /* UL[3] */
    movsd   -104(%rbp), %xmm11
    mulsd   %xmm1, %xmm11
    movsd   48(%rax), %xmm10
    addsd   %xmm10, %xmm11
    movsd   %xmm11, -88(%rbp)      /* UL[4] */

    /* UR[0..4] */
    movq    -80(%rbp), %rax
    movsd   %xmm4, -80(%rbp)       /* UR[0] */
    movsd   %xmm4, %xmm11
    mulsd   %xmm5, %xmm11
    movsd   %xmm11, -72(%rbp)      /* UR[1] */
    movsd   %xmm4, %xmm11
    mulsd   16(%rax), %xmm11
    movsd   %xmm11, -64(%rbp)      /* UR[2] */
    movsd   %xmm4, %xmm11
    mulsd   24(%rax), %xmm11
    movsd   %xmm11, -56(%rbp)      /* UR[3] */
    movsd   -64(%rbp), %xmm11
    mulsd   %xmm4, %xmm11
    movsd   48(%rax), %xmm10
    addsd   %xmm10, %xmm11
    movsd   %xmm11, -48(%rbp)      /* UR[4] */

    /* FL[0..4] */
    movq    -72(%rbp), %rax
    movsd   %xmm1, %xmm11
    mulsd   %xmm2, %xmm11
    movsd   %xmm11, -40(%rbp)      /* FL[0] */
    movsd   %xmm11, %xmm10
    mulsd   %xmm2, %xmm10
    addsd   %xmm3, %xmm10
    movsd   %xmm10, -32(%rbp)      /* FL[1] */
    movsd   %xmm11, %xmm10
    mulsd   16(%rax), %xmm10
    movsd   %xmm10, -24(%rbp)      /* FL[2] */
    movsd   %xmm11, %xmm10
    mulsd   24(%rax), %xmm10
    movsd   %xmm10, -16(%rbp)      /* FL[3] */
    movsd   -88(%rbp), %xmm10
    addsd   %xmm3, %xmm10
    mulsd   %xmm2, %xmm10
    movsd   %xmm10, -8(%rbp)       /* FL[4] */

    /* FR[0..4] */
    movq    -80(%rbp), %rax
    movsd   %xmm4, %xmm11
    mulsd   %xmm5, %xmm11
    movsd   0(%rsp), %xmm10
    movsd   %xmm11, 0(%rsp)        /* FR[0] */
    movsd   %xmm11, %xmm10
    mulsd   %xmm5, %xmm10
    addsd   %xmm6, %xmm10
    movsd   %xmm10, 8(%rsp)        /* FR[1] */
    movsd   %xmm11, %xmm10
    mulsd   16(%rax), %xmm10
    movsd   %xmm10, 16(%rsp)       /* FR[2] */
    movsd   %xmm11, %xmm10
    mulsd   24(%rax), %xmm10
    movsd   %xmm10, 24(%rsp)       /* FR[3] */
    movsd   -48(%rbp), %xmm10
    addsd   %xmm6, %xmm10
    mulsd   %xmm5, %xmm10
    movsd   %xmm10, 32(%rsp)       /* FR[4] */

    /* check hybrid + shock */
    movq    -40(%rbp), %rax
    testq   %rax, %rax
    je      .Lno_hybrid
    movq    -32(%rbp), %rcx
    movq    -64(%rbp), %rdx
    movq    (%rcx,%rdx,8), %rax
    testq   %rax, %rax
    jne     .Lhybrid_shock
    movq    8(%rcx,%rdx,8), %rax
    testq   %rax, %rax
    je      .Lno_hybrid

.Lhybrid_shock:
    /* hybrid and shock != 0 */
    movsd   -88(%rbp), %xmm0
    xorps   %xmm1, %xmm1
    ucomisd %xmm0, %xmm1
    ja      .Luse_FL
    movsd   -96(%rbp), %xmm0
    ucomisd %xmm1, %xmm0
    ja      .Luse_FR
    /* else use blend formula */
    /* compute all 5 components */
    movq    -56(%rbp), %rdi
    movq    -64(%rbp), %rax
    imulq   $40, %rax, %rax
    addq    %rax, %rdi

    /* component 0 */
    movsd   -96(%rbp), %xmm0
    mulsd   -40(%rbp), %xmm0
    movsd   -88(%rbp), %xmm1
    mulsd   0(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   -96(%rbp), %xmm2
    mulsd   -88(%rbp), %xmm2
    movsd   -80(%rbp), %xmm3
    subsd   -120(%rbp), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm0
    movsd   -96(%rbp), %xmm1
    subsd   -88(%rbp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdi)

    /* component 1 */
    movsd   -96(%rbp), %xmm0
    mulsd   -32(%rbp), %xmm0
    movsd   -88(%rbp), %xmm1
    mulsd   8(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   -96(%rbp), %xmm2
    mulsd   -88(%rbp), %xmm2
    movsd   -72(%rbp), %xmm3
    subsd   -112(%rbp), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm0
    movsd   -96(%rbp), %xmm1
    subsd   -88(%rbp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 8(%rdi)

    /* component 2 */
    movsd   -96(%rbp), %xmm0
    mulsd   -24(%rbp), %xmm0
    movsd   -88(%rbp), %xmm1
    mulsd   16(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   -96(%rbp), %xmm2
    mulsd   -88(%rbp), %xmm2
    movsd   -64(%rbp), %xmm3
    subsd   -104(%rbp), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm0
    movsd   -96(%rbp), %xmm1
    subsd   -88(%rbp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 16(%rdi)

    /* component 3 */
    movsd   -96(%rbp), %xmm0
    mulsd   -16(%rbp), %xmm0
    movsd   -88(%rbp), %xmm1
    mulsd   24(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   -96(%rbp), %xmm2
    mulsd   -88(%rbp), %xmm2
    movsd   -56(%rbp), %xmm3
    subsd   -96(%rbp), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm0
    movsd   -96(%rbp), %xmm1
    subsd   -88(%rbp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 24(%rdi)

    /* component 4 */
    movsd   -96(%rbp), %xmm0
    mulsd   -8(%rbp), %xmm0
    movsd   -88(%rbp), %xmm1
    mulsd   32(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   -96(%rbp), %xmm2
    mulsd   -88(%rbp), %xmm2
    movsd   -48(%rbp), %xmm3
    subsd   -88(%rbp), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm0
    movsd   -96(%rbp), %xmm1
    subsd   -88(%rbp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%rdi)

    jmp     .Lcontinue_loop

.Luse_FL:
    movq    -56(%rbp), %rdi
    movq    -64(%rbp), %rax
    imulq   $40, %rax, %rax
    addq    %rax, %rdi
    movsd   -40(%rbp), %xmm0
    movsd   %xmm0, (%rdi)
    movsd   -32(%rbp), %xmm0
    movsd   %xmm0, 8(%rdi)
    movsd   -24(%rbp), %xmm0
    movsd   %xmm0, 16(%rdi)
    movsd   -16(%rbp), %xmm0
    movsd   %xmm0, 24(%rdi)
    movsd   -8(%rbp), %xmm0
    movsd   %xmm0, 32(%rdi)
    jmp     .Lcontinue_loop

.Luse_FR:
    movq    -56(%rbp), %rdi
    movq    -64(%rbp), %rax
    imulq   $40, %rax, %rax
    addq    %rax, %rdi
    movsd   0(%rsp), %xmm0
    movsd   %xmm0, (%rdi)
    movsd   8(%rsp), %xmm0
    movsd   %xmm0, 8(%rdi)
    movsd   16(%rsp), %xmm0
    movsd   %xmm0, 16(%rdi)
    movsd   24(%rsp), %xmm0
    movsd   %xmm0, 24(%rdi)
    movsd   32(%rsp), %xmm0
    movsd   %xmm0, 32(%rdi)
    jmp     .Lcontinue_loop

.Lno_hybrid:
    /* no hybrid or no shock */
    movq    -56(%rbp), %rdi
    movq    -64(%rbp), %rax
    imulq   $40, %rax, %rax
    addq    %rax, %rdi

    movsd   -88(%rbp), %xmm0
    xorps   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jb      .LSL_negative
    /* SL >= 0 -> use FL */
    movsd   -40(%rbp), %xmm0
    movsd   %xmm0, (%rdi)
    movsd   -32(%rbp), %xmm0
    movsd   %xmm0, 8(%rdi)
    movsd   -24(%rbp), %xmm0
    movsd   %xmm0, 16(%rdi)
    movsd   -16(%rbp), %xmm0
    movsd   %xmm0, 24(%rdi)
    movsd   -8(%rbp), %xmm0
    movsd   %xmm0, 32(%rdi)
    jmp     .Lcontinue_loop

.LSL_negative:
    /* compute qs, ps, S, US */
    movsd   -96(%rbp), %xmm0       /* SR */
    subsd   %xmm5, %xmm0           /* SR - uR */
    mulsd   %xmm4, %xmm0           /* rR * (SR-uR) */
    movsd   -88(%rbp), %xmm1       /* SL */
    subsd   %xmm2, %xmm1           /* SL - uL */
    mulsd   %xmm1, %xmm3           /* no, need rL first */
    movsd   %xmm4, %xmm6           /* save rR */
    movsd   %xmm1, %xmm7
    mulsd   %xmm1, %xmm7           /* rL*(SL-uL) */
    subsd   %xmm7, %xmm0           /* rR*(SR-uR) - rL*(SL-uL) */
    movsd   %xmm0, -128(%rbp)      /* denominator */

    /* numerator = rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR */
    movsd   -96(%rbp), %xmm0
    subsd   %xmm5, %xmm0
    mulsd   %xmm4, %xmm0
    mulsd   %xmm5, %xmm0           /* rR*uR*(SR-uR) */
    movsd   -88(%rbp), %xmm1
    subsd   %xmm2, %xmm1
    mulsd   %xmm1, %xmm2
    mulsd   %xmm1, %xmm2           /* rL*uL*(SL-uL) */
    subsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0           /* + pL */
    subsd   %xmm6, %xmm0           /* - pR (xmm6 was pR) */
    divsd   -128(%rbp), %xmm0
    movsd   %xmm0, -136(%rbp)      /* qs */

    /* compute ps */
    movsd   -88(%rbp), %xmm0
    subsd   %xmm2, %xmm0           /* SL - uL */
    mulsd   %xmm1, %xmm0           /* rL * (SL-uL) */
    mulsd   -136(%rbp), %xmm0      /* * qs */
    addsd   %xmm3, %xmm0           /* + pL */
    movsd   %xmm0, -144(%rbp)      /* ps */

    /* determine S, U, FF */
    movsd   -136(%rbp), %xmm0      /* qs */
    xorps   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jb      .Lqs_negative
    /* qs >= 0: use SL, UL, FL */
    movsd   -88(%rbp), %xmm0
    movsd   %xmm0, -152(%rbp)      /* S */
    /* compute US[0..4] */
    movsd   -88(%rbp), %xmm0
    subsd   %xmm2, %xmm0           /* SL-uL */
    movsd   -88(%rbp), %xmm1
    subsd   -136(%rbp), %xmm1      /* SL-qs */
    divsd   %xmm1, %xmm0
    movsd   %xmm0, -160(%rbp)      /* nL/dL */
    /* US[0] = UL[0]*nL/dL */
    movsd   -120(%rbp), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, (%rdi)
    /* US[1] = US[0]*qs */
    mulsd   -136(%rbp), %xmm2
    movsd   %xmm2, 8(%rdi)
    /* US[2] = UL[2]*nL/dL */
    movsd   -104(%rbp), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, 16(%rdi)
    /* US[3] = UL[3]*nL/dL */
    movsd   -96(%rbp), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, 24(%rdi)
    /* US[4] = UL[4]*nL/dL + (ps*qs - pL*uL)/dL */
    movsd   -88(%rbp), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   -144(%rbp), %xmm3
    mulsd   -136(%rbp), %xmm3
    movsd   -72(%rbp), %xmm4       /* pL (?) we need pL */
    /* reload pL from memory */
    movq    -72(%rbp), %rax
    movsd   32(%rax), %xmm4
    mulsd   %xmm2, %xmm4
    subsd   %xmm4, %xmm3
    movsd   -88(%rbp), %xmm5
    subsd   -136(%rbp), %xmm5
    divsd   %xmm5, %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, 32(%rdi)

    /* F[v] = FL[v] + S*(US[v]-UL[v]) */
    movsd   -40(%rbp), %xmm0
    movsd   (%rdi), %xmm1
    subsd   -120(%rbp), %xmm1
    mulsd   -152(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdi)
    movsd   -32(%rbp), %xmm0
    movsd   8(%rdi), %xmm1
    subsd   -112(%rbp), %xmm1
    mulsd   -152(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 8(%rdi)
    movsd   -24(%rbp), %xmm0
    movsd   16(%rdi), %xmm1
    subsd   -104(%rbp), %xmm1
    mulsd   -152(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 16(%rdi)
    movsd   -16(%rbp), %xmm0
    movsd   24(%rdi), %xmm1
    subsd   -96(%rbp), %xmm1
    mulsd   -152(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 24(%rdi)
    movsd   -8(%rbp), %xmm0
    movsd   32(%rdi), %xmm1
    subsd   -88(%rbp), %xmm1
    mulsd   -152(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%rdi)
    jmp     .Lcontinue_loop

.Lqs_negative:
    /* check SR >= 0 */
    movsd   -96(%rbp), %xmm0
    xorps   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jb      .Luse_FR_no_hybrid

    /* SR >= 0: use SR, UR, FR */
    movsd   -96(%rbp), %xmm0
    movsd   %xmm0, -152(%rbp)      /* S */
    /* compute nR/dL etc */
    movsd   -96(%rbp), %xmm0
    subsd   %xmm5, %xmm0           /* SR-uR */
    movsd   -96(%rbp), %xmm1
    subsd   -136(%rbp), %xmm1      /* SR-qs */
    divsd   %xmm1, %xmm0
    movsd   %xmm0, -160(%rbp)      /* nR/dL */
    /* US[0] = UR[0]*nR/dL */
    movsd   -80(%rbp), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, (%rdi)
    /* US[1] = US[0]*qs */
    mulsd   -136(%rbp), %xmm2
    movsd   %xmm2, 8(%rdi)
    /* US[2] = UR[2]*nR/dL */
    movsd   -64(%rbp), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, 16(%rdi)
    /* US[3] = UR[3]*nR/dL */
    movsd   -56(%rbp), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, 24(%rdi)
    /* US[4] = UR[4]*nR/dL + (ps*qs - pR*uR)/dR */
    movsd   -48(%rbp), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   -144(%rbp), %xmm3
    mulsd   -136(%rbp), %xmm3
    movq    -80(%rbp), %rax
    movsd   32(%rax), %xmm4
    mulsd   %xmm5, %xmm4
    subsd   %xmm4, %xmm3
    movsd   -96(%rbp), %xmm5
    subsd   -136(%rbp), %xmm5
    divsd   %xmm5, %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, 32(%rdi)

    /* F[v] = FR[v] + S*(US[v]-UR[v]) */
    movsd   0(%rsp), %xmm0
    movsd   (%rdi), %xmm1
    subsd   -80(%rbp), %xmm1
    mulsd   -152(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdi)
    movsd   8(%rsp), %xmm0
    movsd   8(%rdi), %xmm1
    subsd   -72(%rbp), %xmm1
    mulsd   -152(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 8(%rdi)
    movsd   16(%rsp), %xmm0
    movsd   16(%rdi), %xmm1
    subsd   -64(%rbp), %xmm1
    mulsd   -152(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 16(%rdi)
    movsd   24(%rsp), %xmm0
    movsd   24(%rdi), %xmm1
    subsd   -56(%rbp), %xmm1
    mulsd   -152(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 24(%rdi)
    movsd   32(%rsp), %xmm0
    movsd   32(%rdi), %xmm1
    subsd   -48(%rbp), %xmm1
    mulsd   -152(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%rdi)
    jmp     .Lcontinue_loop

.Luse_FR_no_hybrid:
    /* SR < 0 -> use FR */
    movsd   0(%rsp), %xmm0
    movsd   %xmm0, (%rdi)
    movsd   8(%rsp), %xmm0
    movsd   %xmm0, 8(%rdi)
    movsd   16(%rsp), %xmm0
    movsd   %xmm0, 16(%rdi)
    movsd   24(%rsp), %xmm0
    movsd   %xmm0, 24(%rdi)
    movsd   32(%rsp), %xmm0
    movsd   %xmm0, 32(%rdi)

.Lcontinue_loop:
    incq    -64(%rbp)
    jmp     .Lloop_f

.Lend_loop_f:
    movq    %rbp, %rsp
    popq    %rbp
    ret
