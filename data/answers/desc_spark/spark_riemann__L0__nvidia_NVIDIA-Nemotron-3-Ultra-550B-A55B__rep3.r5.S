.section .rodata
.align 32
LC0:
    .double 0.5

.section .text
.align 16
.globl spark_riemann
.type spark_riemann, @function
spark_riemann:
    /* Prologue */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $400, %rsp            /* 400 bytes for locals, keeps rsp 16-byte aligned */

    /* Save arguments */
    movq    %rdi, %r10            /* n */
    movq    %rsi, %r12            /* qm */
    movq    %rdx, %r13            /* qp */
    movq    %rcx, %r14            /* shock */
    movq    %r8, %r15             /* hybrid */
    movsd   %xmm0, 200(%rsp)      /* tiny */
    movq    16(%rbp), %r11        /* flux (7th argument on stack) */

    /* Load constants */
    movsd   LC0(%rip), %xmm13     /* 0.5 */
    movsd   200(%rsp), %xmm14     /* tiny */
    xorpd   %xmm15, %xmm15        /* zero */

    /* Loop index f = 0 */
    xorq    %rbx, %rbx

.Lloop:
    cmpq    %r10, %rbx
    jg      .Lendloop

    /* Compute base pointers:
     * L = qp + 56*f
     * R = qm + 56*(f+1) = qm + 56*f + 56
     * F = flux + 40*f
     */
    leaq    (%r13,%rbx,8), %rax
    leaq    (%rax,%rbx,4), %rax           /* %rax = qp + 56*f */
    leaq    (%r12,%rbx,8), %rdx
    leaq    (%rdx,%rbx,4), %rdx
    addq    $56, %rdx                     /* %rdx = qm + 56*(f+1) */
    leaq    (%r11,%rbx,8), %rcx
    leaq    (%rcx,%rbx,2), %rcx           /* %rcx = flux + 40*f */

    /* Load L state (7 doubles) */
    movsd   (%rax), %xmm1                 /* rL */
    movsd   8(%rax), %xmm2                /* uL */
    movsd   16(%rax), %xmm3               /* vL */
    movsd   24(%rax), %xmm4               /* wL */
    movsd   32(%rax), %xmm5               /* pL */
    movsd   40(%rax), %xmm6               /* gammaL */
    movsd   48(%rax), %xmm7               /* rhoeL */

    /* Load R state (7 doubles) */
    movsd   (%rdx), %xmm8                 /* rR */
    movsd   8(%rdx), %xmm9                /* uR */
    movsd   16(%rdx), %xmm10              /* vR */
    movsd   24(%rdx), %xmm0               /* wR */
    movsd   32(%rdx), %xmm12              /* pR */
    movsd   40(%rdx), %xmm9               /* gammaR (overwrite uR temporarily) */
    movsd   %xmm9, 216(%rsp)              /* save gammaR */
    movsd   48(%rdx), %xmm11              /* rhoeR */
    /* Now we have:
     * xmm1=rL, xmm2=uL, xmm3=vL, xmm4=wL, xmm5=pL, xmm6=gammaL, xmm7=rhoeL
     * xmm8=rR, xmm9=gammaR, xmm10=vR, xmm0=wR, xmm12=pR, xmm11=rhoeR
     * xmm13=0.5, xmm14=tiny, xmm15=0
     * uR is still in memory at 8(%rdx), reload when needed
     */

    /* Save pL, pR to stack (so we can overwrite xmm5, xmm12 for cL, cR) */
    movsd   %xmm5, 208(%rsp)              /* pL */
    movsd   %xmm12, 224(%rsp)             /* pR */

    /* Tiny check: if (rL<tiny && rL>0) || (rR<tiny && rR>0) || (pL<tiny && pL>0) || (pR<tiny && pR>0) */
    /* Check rL */
    ucomisd %xmm1, %xmm14                 /* tiny < rL? */
    ja      .Lcheck_rR                    /* if rL > tiny, skip */
    ucomisd %xmm15, %xmm1                 /* 0 < rL? */
    jbe     .Lcheck_rR                    /* if rL <= 0, skip */
    jmp     .Lzero_flux                   /* rL < tiny and rL > 0 */

.Lcheck_rR:
    ucomisd %xmm8, %xmm14
    ja      .Lcheck_pL
    ucomisd %xmm15, %xmm8
    jbe     .Lcheck_pL
    jmp     .Lzero_flux

.Lcheck_pL:
    ucomisd %xmm5, %xmm14
    ja      .Lcheck_pR
    ucomisd %xmm15, %xmm5
    jbe     .Lcheck_pR
    jmp     .Lzero_flux

.Lcheck_pR:
    ucomisd %xmm12, %xmm14
    ja      .Lcompute_c
    ucomisd %xmm15, %xmm12
    jbe     .Lcompute_c
    jmp     .Lzero_flux

.Lzero_flux:
    movupd  %xmm15, (%rcx)                /* F[0],F[1] */
    movupd  %xmm15, 16(%rcx)              /* F[2],F[3] */
    movsd   %xmm15, 32(%rcx)              /* F[4] */
    jmp     .Lnext_iter

.Lcompute_c:
    /* cL = sqrt(gammaL * pL / rL) */
    movsd   %xmm1, %xmm0                  /* rL */
    divsd   %xmm0, %xmm5                  /* pL/rL (xmm5 = pL/rL) */
    mulsd   %xmm6, %xmm5                  /* gammaL * pL/rL */
    sqrtsd  %xmm5, %xmm5                  /* cL */
    /* cR = sqrt(gammaR * pR / rR) */
    movsd   %xmm8, %xmm0                  /* rR */
    divsd   %xmm0, %xmm12                 /* pR/rR */
    mulsd   216(%rsp), %xmm12             /* gammaR * pR/rR */
    sqrtsd  %xmm12, %xmm12                /* cR */

    /* SL = min(uL - cL, uR - cR) */
    movsd   %xmm2, %xmm0                  /* uL */
    subsd   %xmm5, %xmm0                  /* uL - cL */
    movsd   8(%rdx), %xmm1                /* uR (reload) */
    subsd   %xmm12, %xmm1                 /* uR - cR */
    movsd   %xmm0, %xmm13                 /* SL candidate */
    ucomisd %xmm1, %xmm0
    jbe     .Lsl_done
    movsd   %xmm1, %xmm13                 /* SL = uR - cR */
.Lsl_done:
    /* SR = max(uL + cL, uR + cR) */
    movsd   %xmm2, %xmm0                  /* uL */
    addsd   %xmm5, %xmm0                  /* uL + cL */
    movsd   8(%rdx), %xmm1                /* uR (reload) */
    addsd   %xmm12, %xmm1                 /* uR + cR */
    movsd   %xmm0, %xmm14                 /* SR candidate */
    ucomisd %xmm1, %xmm0
    jae     .Lsr_done
    movsd   %xmm1, %xmm14                 /* SR = uR + cR */
.Lsr_done:
    /* Save SL, SR */
    movsd   %xmm13, 232(%rsp)             /* SL */
    movsd   %xmm14, 240(%rsp)             /* SR */

    /* u2L = uL^2 + vL^2 + wL^2 */
    movsd   %xmm2, %xmm0
    mulsd   %xmm2, %xmm0                  /* uL^2 */
    movsd   %xmm3, %xmm1
    mulsd   %xmm3, %xmm1                  /* vL^2 */
    addsd   %xmm1, %xmm0
    movsd   %xmm4, %xmm1
    mulsd   %xmm4, %xmm1                  /* wL^2 */
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 248(%rsp)              /* u2L */

    /* u2R = uR^2 + vR^2 + wR^2 */
    movsd   8(%rdx), %xmm0                /* uR */
    mulsd   %xmm0, %xmm0                  /* uR^2 */
    movsd   %xmm10, %xmm1
    mulsd   %xmm10, %xmm1                 /* vR^2 */
    addsd   %xmm1, %xmm0
    movsd   24(%rdx), %xmm1               /* wR */
    mulsd   %xmm1, %xmm1                  /* wR^2 */
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 256(%rsp)              /* u2R */

    /* Compute UL[5], UR[5], FL[5], FR[5] on stack */
    /* UL[0] = rL; UL[1] = rL*uL; UL[2] = rL*vL; UL[3] = rL*wL; UL[4] = 0.5*rL*u2L + rhoeL */
    movsd   %xmm1, 0(%rsp)                /* UL[0] = rL */
    movsd   %xmm1, %xmm0
    mulsd   %xmm2, %xmm0                  /* rL*uL */
    movsd   %xmm0, 8(%rsp)                /* UL[1] */
    movsd   %xmm1, %xmm0
    mulsd   %xmm3, %xmm0                  /* rL*vL */
    movsd   %xmm0, 16(%rsp)               /* UL[2] */
    movsd   %xmm1, %xmm0
    mulsd   %xmm4, %xmm0                  /* rL*wL */
    movsd   %xmm0, 24(%rsp)               /* UL[3] */
    movsd   %xmm1, %xmm0
    mulsd   248(%rsp), %xmm0              /* rL*u2L */
    mulsd   %xmm13, %xmm0                 /* 0.5*rL*u2L */
    addsd   %xmm7, %xmm0                  /* + rhoeL */
    movsd   %xmm0, 32(%rsp)               /* UL[4] */

    /* UR[0] = rR; UR[1] = rR*uR; UR[2] = rR*vR; UR[3] = rR*wR; UR[4] = 0.5*rR*u2R + rhoeR */
    movsd   %xmm8, 40(%rsp)               /* UR[0] = rR */
    movsd   8(%rdx), %xmm0                /* uR */
    mulsd   %xmm8, %xmm0                  /* rR*uR */
    movsd   %xmm0, 48(%rsp)               /* UR[1] */
    movsd   %xmm8, %xmm0
    mulsd   %xmm10, %xmm0                 /* rR*vR */
    movsd   %xmm0, 56(%rsp)               /* UR[2] */
    movsd   %xmm8, %xmm0
    mulsd   24(%rdx), %xmm0               /* rR*wR */
    movsd   %xmm0, 64(%rsp)               /* UR[3] */
    movsd   %xmm8, %xmm0
    mulsd   256(%rsp), %xmm0              /* rR*u2R */
    mulsd   %xmm13, %xmm0                 /* 0.5*rR*u2R */
    addsd   %xmm11, %xmm0                 /* + rhoeR */
    movsd   %xmm0, 72(%rsp)               /* UR[4] */

    /* FL[0] = rL*uL; FL[1] = FL[0]*uL + pL; FL[2] = FL[0]*vL; FL[3] = FL[0]*wL; FL[4] = (UL[4]+pL)*uL */
    movsd   8(%rsp), %xmm0                /* FL[0] = rL*uL */
    movsd   %xmm0, 80(%rsp)
    movsd   %xmm0, %xmm1
    mulsd   %xmm2, %xmm1                  /* FL[0]*uL */
    addsd   208(%rsp), %xmm1              /* + pL */
    movsd   %xmm1, 88(%rsp)               /* FL[1] */
    movsd   %xmm0, %xmm1
    mulsd   %xmm3, %xmm1                  /* FL[0]*vL */
    movsd   %xmm1, 96(%rsp)               /* FL[2] */
    movsd   %xmm0, %xmm1
    mulsd   %xmm4, %xmm1                  /* FL[0]*wL */
    movsd   %xmm1, 104(%rsp)              /* FL[3] */
    movsd   32(%rsp), %xmm1               /* UL[4] */
    addsd   208(%rsp), %xmm1              /* UL[4]+pL */
    mulsd   %xmm2, %xmm1                  /* *uL */
    movsd   %xmm1, 112(%rsp)              /* FL[4] */

    /* FR[0] = rR*uR; FR[1] = FR[0]*uR + pR; FR[2] = FR[0]*vR; FR[3] = FR[0]*wR; FR[4] = (UR[4]+pR)*uR */
    movsd   48(%rsp), %xmm0               /* FR[0] = rR*uR */
    movsd   %xmm0, 120(%rsp)
    movsd   %xmm0, %xmm1
    mulsd   8(%rdx), %xmm1                /* FR[0]*uR */
    addsd   224(%rsp), %xmm1              /* + pR */
    movsd   %xmm1, 128(%rsp)              /* FR[1] */
    movsd   %xmm0, %xmm1
    mulsd   %xmm10, %xmm1                 /* FR[0]*vR */
    movsd   %xmm1, 136(%rsp)              /* FR[2] */
    movsd   %xmm0, %xmm1
    mulsd   24(%rdx), %xmm1               /* FR[0]*wR */
    movsd   %xmm1, 144(%rsp)              /* FR[3] */
    movsd   72(%rsp), %xmm1               /* UR[4] */
    addsd   224(%rsp), %xmm1              /* UR[4]+pR */
    mulsd   8(%rdx), %xmm1                /* *uR */
    movsd   %xmm1, 152(%rsp)              /* FR[4] */

    /* Check hybrid and shock */
    testq   %r15, %r15                    /* hybrid */
    jz      .Lno_hybrid
    /* shock[f] or shock[f+1] */
    movq    (%r14,%rbx,8), %rax           /* shock[f] */
    testq   %rax, %rax
    jnz     .Lhybrid_branch
    movq    8(%r14,%rbx,8), %rax          /* shock[f+1] */
    testq   %rax, %rax
    jz      .Lno_hybrid

.Lhybrid_branch:
    /* Hybrid Riemann solver */
    movsd   232(%rsp), %xmm0              /* SL */
    ucomisd %xmm15, %xmm0                 /* SL > 0? */
    jbe     .Lcheck_sr_neg
    /* SL > 0: F = FL */
    movupd  80(%rsp), %xmm0               /* FL[0],FL[1] */
    movupd  %xmm0, (%rcx)
    movupd  96(%rsp), %xmm0               /* FL[2],FL[3] */
    movupd  %xmm0, 16(%rcx)
    movsd   112(%rsp), %xmm0              /* FL[4] */
    movsd   %xmm0, 32(%rcx)
    jmp     .Lnext_iter

.Lcheck_sr_neg:
    movsd   240(%rsp), %xmm0              /* SR */
    ucomisd %xmm0, %xmm15                 /* SR < 0? */
    jbe     .Lhybrid_else
    /* SR < 0: F = FR */
    movupd  120(%rsp), %xmm0              /* FR[0],FR[1] */
    movupd  %xmm0, (%rcx)
    movupd  136(%rsp), %xmm0              /* FR[2],FR[3] */
    movupd  %xmm0, 16(%rcx)
    movsd   152(%rsp), %xmm0              /* FR[4] */
    movsd   %xmm0, 32(%rcx)
    jmp     .Lnext_iter

.Lhybrid_else:
    /* F = (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
    movsd   240(%rsp), %xmm0              /* SR */
    movsd   232(%rsp), %xmm1              /* SL */
    subsd   %xmm1, %xmm0                  /* SR-SL */
    movsd   %xmm0, 264(%rsp)              /* denom */
    /* Compute for each v=0..4 */
    /* v=0 */
    movsd   80(%rsp), %xmm2               /* FL[0] */
    mulsd   240(%rsp), %xmm2              /* SR*FL[0] */
    movsd   120(%rsp), %xmm3              /* FR[0] */
    mulsd   232(%rsp), %xmm3              /* SL*FR[0] */
    subsd   %xmm3, %xmm2                  /* SR*FL - SL*FR */
    movsd   40(%rsp), %xmm3               /* UR[0] */
    subsd   0(%rsp), %xmm3                /* UR[0]-UL[0] */
    mulsd   232(%rsp), %xmm3              /* SL*(UR-UL) */
    mulsd   240(%rsp), %xmm3              /* SR*SL*(UR-UL) */
    addsd   %xmm3, %xmm2
    divsd   264(%rsp), %xmm2
    movsd   %xmm2, (%rcx)                 /* F[0] */
    /* v=1 */
    movsd   88(%rsp), %xmm2
    mulsd   240(%rsp), %xmm2
    movsd   128(%rsp), %xmm3
    mulsd   232(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    movsd   48(%rsp), %xmm3
    subsd   8(%rsp), %xmm3
    mulsd   232(%rsp), %xmm3
    mulsd   240(%rsp), %xmm3
    addsd   %xmm3, %xmm2
    divsd   264(%rsp), %xmm2
    movsd   %xmm2, 8(%rcx)
    /* v=2 */
    movsd   96(%rsp), %xmm2
    mulsd   240(%rsp), %xmm2
    movsd   136(%rsp), %xmm3
    mulsd   232(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    movsd   56(%rsp), %xmm3
    subsd   16(%rsp), %xmm3
    mulsd   232(%rsp), %xmm3
    mulsd   240(%rsp), %xmm3
    addsd   %xmm3, %xmm2
    divsd   264(%rsp), %xmm2
    movsd   %xmm2, 16(%rcx)
    /* v=3 */
    movsd   104(%rsp), %xmm2
    mulsd   240(%rsp), %xmm2
    movsd   144(%rsp), %xmm3
    mulsd   232(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    movsd   64(%rsp), %xmm3
    subsd   24(%rsp), %xmm3
    mulsd   232(%rsp), %xmm3
    mulsd   240(%rsp), %xmm3
    addsd   %xmm3, %xmm2
    divsd   264(%rsp), %xmm2
    movsd   %xmm2, 24(%rcx)
    /* v=4 */
    movsd   112(%rsp), %xmm2
    mulsd   240(%rsp), %xmm2
    movsd   152(%rsp), %xmm3
    mulsd   232(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    movsd   72(%rsp), %xmm3
    subsd   32(%rsp), %xmm3
    mulsd   232(%rsp), %xmm3
    mulsd   240(%rsp), %xmm3
    addsd   %xmm3, %xmm2
    divsd   264(%rsp), %xmm2
    movsd   %xmm2, 32(%rcx)
    jmp     .Lnext_iter

.Lno_hybrid:
    /* Non-hybrid */
    movsd   232(%rsp), %xmm0              /* SL */
    ucomisd %xmm15, %xmm0                 /* SL >= 0? */
    jb      .Lcheck_qs
    /* SL >= 0: F = FL */
    movupd  80(%rsp), %xmm0
    movupd  %xmm0, (%rcx)
    movupd  96(%rsp), %xmm0
    movupd  %xmm0, 16(%rcx)
    movsd   112(%rsp), %xmm0
    movsd   %xmm0, 32(%rcx)
    jmp     .Lnext_iter

.Lcheck_qs:
    /* qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR) / (rR*(SR-uR) - rL*(SL-uL)) */
    /* Compute nR = SR - uR, nL = SL - uL */
    movsd   240(%rsp), %xmm0              /* SR */
    subsd   8(%rdx), %xmm0                /* SR - uR */
    movsd   %xmm0, 272(%rsp)              /* nR */
    movsd   232(%rsp), %xmm0              /* SL */
    subsd   %xmm2, %xmm0                  /* SL - uL */
    movsd   %xmm0, 280(%rsp)              /* nL */
    /* rR*uR*nR */
    movsd   %xmm8, %xmm0                  /* rR */
    mulsd   8(%rdx), %xmm0                /* rR*uR */
    mulsd   272(%rsp), %xmm0              /* rR*uR*nR */
    /* rL*uL*nL */
    movsd   %xmm1, %xmm1                  /* rL */
    mulsd   %xmm2, %xmm1                  /* rL*uL */
    mulsd   280(%rsp), %xmm1              /* rL*uL*nL */
    subsd   %xmm1, %xmm0                  /* rR*uR*nR - rL*uL*nL */
    addsd   208(%rsp), %xmm0              /* + pL */
    subsd   224(%rsp), %xmm0              /* - pR */
    movsd   %xmm0, 288(%rsp)              /* numerator */
    /* denominator: rR*nR - rL*nL */
    movsd   %xmm8, %xmm0                  /* rR */
    mulsd   272(%rsp), %xmm0              /* rR*nR */
    movsd   0(%rsp), %xmm1                /* rL */
    mulsd   280(%rsp), %xmm1              /* rL*nL */
    subsd   %xmm1, %xmm0                  /* rR*nR - rL*nL */
    movsd   %xmm0, 296(%rsp)              /* denominator */
    divsd   296(%rsp), %xmm0              /* qs */
    movsd   %xmm0, 304(%rsp)              /* qs */

    /* nL = SL - uL (already in 280), dL = SL - qs */
    movsd   232(%rsp), %xmm0              /* SL */
    subsd   304(%rsp), %xmm0              /* SL - qs */
    movsd   %xmm0, 312(%rsp)              /* dL */
    /* nR = SR - uR (already in 272), dR = SR - qs */
    movsd   240(%rsp), %xmm0              /* SR */
    subsd   304(%rsp), %xmm0              /* SR - qs */
    movsd   %xmm0, 320(%rsp)              /* dR */
    /* ps = rL*nL*(qs-uL) + pL */
    movsd   0(%rsp), %xmm0                /* rL */
    mulsd   280(%rsp), %xmm0              /* rL*nL */
    movsd   304(%rsp), %xmm1              /* qs */
    subsd   %xmm2, %xmm1                  /* qs - uL */
    mulsd   %xmm1, %xmm0                  /* rL*nL*(qs-uL) */
    addsd   208(%rsp), %xmm0              /* + pL */
    movsd   %xmm0, 328(%rsp)              /* ps */

    /* Check qs >= 0 */
    movsd   304(%rsp), %xmm0              /* load qs */
    ucomisd %xmm15, %xmm0                 /* compare 0 with qs */
    jb      .Lcheck_sr_pos                /* jump if qs < 0 */
    /* qs >= 0: S=SL, U=UL, FF=FL */
    movsd   232(%rsp), %xmm0              /* SL -> S */
    movsd   %xmm0, 336(%rsp)
    /* US[0] = UL[0] * nL / dL */
    movsd   0(%rsp), %xmm0                /* UL[0] */
    mulsd   280(%rsp), %xmm0              /* * nL */
    divsd   312(%rsp), %xmm0              /* / dL */
    movsd   %xmm0, 160(%rsp)              /* US[0] */
    /* US[1] = US[0] * qs */
    mulsd   304(%rsp), %xmm0
    movsd   %xmm0, 168(%rsp)              /* US[1] */
    /* US[2] = UL[2] * nL / dL */
    movsd   16(%rsp), %xmm0               /* UL[2] */
    mulsd   280(%rsp), %xmm0
    divsd   312(%rsp), %xmm0
    movsd   %xmm0, 176(%rsp)              /* US[2] */
    /* US[3] = UL[3] * nL / dL */
    movsd   24(%rsp), %xmm0               /* UL[3] */
    mulsd   280(%rsp), %xmm0
    divsd   312(%rsp), %xmm0
    movsd   %xmm0, 184(%rsp)              /* US[3] */
    /* US[4] = UL[4] * nL / dL + (ps*qs - pL*uL)/dL */
    movsd   32(%rsp), %xmm0               /* UL[4] */
    mulsd   280(%rsp), %xmm0
    divsd   312(%rsp), %xmm0
    movsd   %xmm0, 192(%rsp)              /* part1 */
    movsd   328(%rsp), %xmm0              /* ps */
    mulsd   304(%rsp), %xmm0              /* ps*qs */
    movsd   208(%rsp), %xmm1              /* pL */
    mulsd   %xmm2, %xmm1                  /* pL*uL */
    subsd   %xmm1, %xmm0                  /* ps*qs - pL*uL */
    divsd   312(%rsp), %xmm0
    addsd   192(%rsp), %xmm0
    movsd   %xmm0, 192(%rsp)              /* US[4] */
    /* F = FF + S*(US-U) */
    /* v=0 */
    movsd   160(%rsp), %xmm0              /* US[0] */
    subsd   0(%rsp), %xmm0                /* US[0]-UL[0] */
    mulsd   336(%rsp), %xmm0              /* S*(US-U) */
    addsd   80(%rsp), %xmm0               /* + FL[0] */
    movsd   %xmm0, (%rcx)
    /* v=1 */
    movsd   168(%rsp), %xmm0
    subsd   8(%rsp), %xmm0
    mulsd   336(%rsp), %xmm0
    addsd   88(%rsp), %xmm0
    movsd   %xmm0, 8(%rcx)
    /* v=2 */
    movsd   176(%rsp), %xmm0
    subsd   16(%rsp), %xmm0
    mulsd   336(%rsp), %xmm0
    addsd   96(%rsp), %xmm0
    movsd   %xmm0, 16(%rcx)
    /* v=3 */
    movsd   184(%rsp), %xmm0
    subsd   24(%rsp), %xmm0
    mulsd   336(%rsp), %xmm0
    addsd   104(%rsp), %xmm0
    movsd   %xmm0, 24(%rcx)
    /* v=4 */
    movsd   192(%rsp), %xmm0
    subsd   32(%rsp), %xmm0
    mulsd   336(%rsp), %xmm0
    addsd   112(%rsp), %xmm0
    movsd   %xmm0, 32(%rcx)
    jmp     .Lnext_iter

.Lcheck_sr_pos:
    /* qs < 0, check SR >= 0 */
    movsd   240(%rsp), %xmm0              /* load SR */
    ucomisd %xmm15, %xmm0                 /* compare 0 with SR */
    jb      .Lfr_branch                   /* jump if SR < 0 */
    /* SR >= 0: S=SR, U=UR, FF=FR */
    movsd   240(%rsp), %xmm0              /* SR -> S */
    movsd   %xmm0, 336(%rsp)
    /* US[0] = UR[0] * nR / dR */
    movsd   40(%rsp), %xmm0               /* UR[0] */
    mulsd   272(%rsp), %xmm0              /* * nR */
    divsd   320(%rsp), %xmm0              /* / dR */
    movsd   %xmm0, 160(%rsp)              /* US[0] */
    /* US[1] = US[0] * qs */
    mulsd   304(%rsp), %xmm0
    movsd   %xmm0, 168(%rsp)
    /* US[2] = UR[2] * nR / dR */
    movsd   56(%rsp), %xmm0               /* UR[2] */
    mulsd   272(%rsp), %xmm0
    divsd   320(%rsp), %xmm0
    movsd   %xmm0, 176(%rsp)
    /* US[3] = UR[3] * nR / dR */
    movsd   64(%rsp), %xmm0               /* UR[3] */
    mulsd   272(%rsp), %xmm0
    divsd   320(%rsp), %xmm0
    movsd   %xmm0, 184(%rsp)
    /* US[4] = UR[4] * nR / dR + (ps*qs - pR*uR)/dR */
    movsd   72(%rsp), %xmm0               /* UR[4] */
    mulsd   272(%rsp), %xmm0
    divsd   320(%rsp), %xmm0
    movsd   %xmm0, 192(%rsp)
    movsd   328(%rsp), %xmm0              /* ps */
    mulsd   304(%rsp), %xmm0              /* ps*qs */
    movsd   224(%rsp), %xmm1              /* pR */
    mulsd   8(%rdx), %xmm1                /* pR*uR */
    subsd   %xmm1, %xmm0
    divsd   320(%rsp), %xmm0
    addsd   192(%rsp), %xmm0
    movsd   %xmm0, 192(%rsp)
    /* F = FF + S*(US-U) */
    /* v=0 */
    movsd   160(%rsp), %xmm0
    subsd   40(%rsp), %xmm0
    mulsd   336(%rsp), %xmm0
    addsd   120(%rsp), %xmm0
    movsd   %xmm0, (%rcx)
    /* v=1 */
    movsd   168(%rsp), %xmm0
    subsd   48(%rsp), %xmm0
    mulsd   336(%rsp), %xmm0
    addsd   128(%rsp), %xmm0
    movsd   %xmm0, 8(%rcx)
    /* v=2 */
    movsd   176(%rsp), %xmm0
    subsd   56(%rsp), %xmm0
    mulsd   336(%rsp), %xmm0
    addsd   136(%rsp), %xmm0
    movsd   %xmm0, 16(%rcx)
    /* v=3 */
    movsd   184(%rsp), %xmm0
    subsd   64(%rsp), %xmm0
    mulsd   336(%rsp), %xmm0
    addsd   144(%rsp), %xmm0
    movsd   %xmm0, 24(%rcx)
    /* v=4 */
    movsd   192(%rsp), %xmm0
    subsd   72(%rsp), %xmm0
    mulsd   336(%rsp), %xmm0
    addsd   152(%rsp), %xmm0
    movsd   %xmm0, 32(%rcx)
    jmp     .Lnext_iter

.Lfr_branch:
    /* else: F = FR */
    movupd  120(%rsp), %xmm0
    movupd  %xmm0, (%rcx)
    movupd  136(%rsp), %xmm0
    movupd  %xmm0, 16(%rcx)
    movsd   152(%rsp), %xmm0
    movsd   %xmm0, 32(%rcx)

.Lnext_iter:
    incq    %rbx
    jmp     .Lloop

.Lendloop:
    /* Epilogue */
    movq    %rbp, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spark_riemann, .-spark_riemann
