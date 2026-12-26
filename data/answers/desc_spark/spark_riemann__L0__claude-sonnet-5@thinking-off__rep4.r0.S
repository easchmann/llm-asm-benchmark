/* spark_riemann: HLLC/HLL Riemann solver, x86-64 SysV, AT&T syntax */
    .text
    .globl spark_riemann
    .type spark_riemann,@function

/*
    void spark_riemann(long n, const double *qm, const double *qp,
                        const long *shock, long hybrid, double tiny,
                        double *flux)
    rdi=n  rsi=qm  rdx=qp  rcx=shock  r8=hybrid  xmm0=tiny  r9=flux
*/

spark_riemann:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    sub     $280, %rsp      /* local scratch: tiny(8) + UL/UR/FL/FR (4*40=160) + US(40) + misc(72) */

    movq    %rdi, %r10      /* n */
    movq    %rsi, %r11      /* qm */
    movq    %rdx, %r12      /* qp */
    movq    %rcx, %r13      /* shock */
    movq    %r8,  %r14      /* hybrid */
    movq    %r9,  %rbx      /* flux (base) -- use rbx for flux base, r15 for loop idx */
    movsd   %xmm0, 0(%rsp)  /* tiny */

    xorq    %r15, %r15      /* f = 0 */

.Lloop:
    cmpq    %r10, %r15
    jg      .Ldone

    /* L = qp + 7*f */
    movq    %r15, %rax
    imulq   $7, %rax, %rax
    leaq    (%r12,%rax,8), %r8      /* L */
    /* R = qm + 7*(f+1) */
    movq    %r15, %rax
    incq    %rax
    imulq   $7, %rax, %rax
    leaq    (%r11,%rax,8), %r9      /* R */
    /* F = flux + 5*f */
    movq    %r15, %rax
    imulq   $5, %rax, %rax
    leaq    (%rbx,%rax,8), %rbp     /* F */

    movsd   0(%r8), %xmm0    /* rL */
    movsd   8(%r8), %xmm1    /* uL */
    movsd   32(%r8), %xmm2   /* pL */
    movsd   0(%r9), %xmm3    /* rR */
    movsd   8(%r9), %xmm4    /* uR */
    movsd   32(%r9), %xmm5   /* pR */

    movsd   0(%rsp), %xmm6   /* tiny */
    xorpd   %xmm7, %xmm7     /* 0.0 */
    xorl    %eax, %eax

    movsd   %xmm0, %xmm8
    ucomisd %xmm6, %xmm8
    jae     10f
    ucomisd %xmm7, %xmm8
    jbe     10f
    movl    $1, %eax
10:
    movsd   %xmm3, %xmm8
    ucomisd %xmm6, %xmm8
    jae     11f
    ucomisd %xmm7, %xmm8
    jbe     11f
    movl    $1, %eax
11:
    movsd   %xmm2, %xmm8
    ucomisd %xmm6, %xmm8
    jae     12f
    ucomisd %xmm7, %xmm8
    jbe     12f
    movl    $1, %eax
12:
    movsd   %xmm5, %xmm8
    ucomisd %xmm6, %xmm8
    jae     13f
    ucomisd %xmm7, %xmm8
    jbe     13f
    movl    $1, %eax
13:
    testl   %eax, %eax
    jz      .Lnormal

    xorpd   %xmm8, %xmm8
    movsd   %xmm8, 0(%rbp)
    movsd   %xmm8, 8(%rbp)
    movsd   %xmm8, 16(%rbp)
    movsd   %xmm8, 24(%rbp)
    movsd   %xmm8, 32(%rbp)
    jmp     .Lnext

.Lnormal:
    /* Save rL,uL,pL,rR,uR,pR into stack slots to free xmm regs freely */
    movsd   %xmm0, 8(%rsp)     /* rL */
    movsd   %xmm1, 16(%rsp)    /* uL */
    movsd   %xmm2, 24(%rsp)    /* pL */
    movsd   %xmm3, 32(%rsp)    /* rR */
    movsd   %xmm4, 40(%rsp)    /* uR */
    movsd   %xmm5, 48(%rsp)    /* pR */

    /* cL = sqrt(gammaL*pL/rL) */
    movsd   40(%r8), %xmm0     /* gammaL */
    mulsd   24(%rsp), %xmm0    /* *pL */
    divsd   8(%rsp), %xmm0     /* /rL */
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 56(%rsp)    /* cL */

    movsd   40(%r9), %xmm0     /* gammaR */
    mulsd   48(%rsp), %xmm0    /* *pR */
    divsd   32(%rsp), %xmm0    /* /rR */
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 64(%rsp)    /* cR */

    /* SL = min(uL-cL, uR-cR) */
    movsd   16(%rsp), %xmm0    /* uL */
    subsd   56(%rsp), %xmm0    /* uL-cL */
    movsd   40(%rsp), %xmm1    /* uR */
    subsd   64(%rsp), %xmm1    /* uR-cR */
    movsd   %xmm0, %xmm2
    minsd   %xmm1, %xmm2
    movsd   %xmm2, 72(%rsp)    /* SL */

    /* SR = max(uL+cL, uR+cR) */
    movsd   16(%rsp), %xmm0
    addsd   56(%rsp), %xmm0
    movsd   40(%rsp), %xmm1
    addsd   64(%rsp), %xmm1
    movsd   %xmm0, %xmm2
    maxsd   %xmm1, %xmm2
    movsd   %xmm2, 80(%rsp)    /* SR */

    /* u2L = uL^2+vyL^2+vzL^2 */
    movsd   16(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   16(%r8), %xmm1       /* vyL */
    movsd   %xmm1, %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    movsd   24(%r8), %xmm1       /* vzL */
    movsd   %xmm1, %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0          /* u2L */
    movsd   %xmm0, 88(%rsp)       /* u2L */

    /* u2R */
    movsd   40(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   16(%r9), %xmm1
    movsd   %xmm1, %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    movsd   24(%r9), %xmm1
    movsd   %xmm1, %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, 96(%rsp)      /* u2R */

    /* UL: slots 104..143 (5 doubles) */
    movsd   8(%rsp), %xmm0        /* rL */
    movsd   %xmm0, 104(%rsp)      /* UL0 */
    movsd   16(%rsp), %xmm1       /* uL */
    mulsd   %xmm0, %xmm1          /* rL*uL */
    movsd   %xmm1, 112(%rsp)      /* UL1 */
    movsd   16(%r8), %xmm1        /* vyL */
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 120(%rsp)      /* UL2 */
    movsd   24(%r8), %xmm1        /* vzL */
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 128(%rsp)      /* UL3 */
    /* UL4 = 0.5*rL*u2L + rhoeL */
    movsd   88(%rsp), %xmm1       /* u2L */
    mulsd   %xmm0, %xmm1          /* rL*u2L */
    movsd   $0, %eax              /* dummy to appease assembler alignment (no-op) */
    mulsd   .LC_half(%rip), %xmm1
    addsd   48(%r8), %xmm1        /* + rhoeL */
    movsd   %xmm1, 136(%rsp)      /* UL4 */

    /* UR: slots 144..183 */
    movsd   32(%rsp), %xmm0       /* rR */
    movsd   %xmm0, 144(%rsp)      /* UR0 */
    movsd   40(%rsp), %xmm1       /* uR */
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 152(%rsp)      /* UR1 */
    movsd   16(%r9), %xmm1        /* vyR */
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 160(%rsp)      /* UR2 */
    movsd   24(%r9), %xmm1        /* vzR */
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 168(%rsp)      /* UR3 */
    movsd   96(%rsp), %xmm1       /* u2R */
    mulsd   %xmm0, %xmm1
    mulsd   .LC_half(%rip), %xmm1
    addsd   48(%r9), %xmm1        /* + rhoeR */
    movsd   %xmm1, 176(%rsp)      /* UR4 */

    /* FL: slots 184..223 */
    movsd   8(%rsp), %xmm0        /* rL */
    movsd   16(%rsp), %xmm1       /* uL */
    mulsd   %xmm1, %xmm0          /* FL0 = rL*uL */
    movsd   %xmm0, 184(%rsp)      /* FL0 */
    movsd   %xmm0, %xmm2
    mulsd   16(%rsp), %xmm2       /* FL0*uL */
    addsd   24(%rsp), %xmm2       /* + pL */
    movsd   %xmm2, 192(%rsp)      /* FL1 */
    movsd   %xmm0, %xmm2
    mulsd   16(%r8), %xmm2        /* FL0*vyL */
    movsd   %xmm2, 200(%rsp)      /* FL2 */
    movsd   %xmm0, %xmm2
    mulsd   24(%r8), %xmm2        /* FL0*vzL */
    movsd   %xmm2, 208(%rsp)      /* FL3 */
    movsd   136(%rsp), %xmm2      /* UL4 */
    addsd   24(%rsp), %xmm2       /* +pL */
    mulsd   16(%rsp), %xmm2       /* *uL */
    movsd   %xmm2, 216(%rsp)      /* FL4 */

    /* FR: slots 224..263 */
    movsd   32(%rsp), %xmm0       /* rR */
    movsd   40(%rsp), %xmm1       /* uR */
    mulsd   %xmm1, %xmm0          /* FR0 */
    movsd   %xmm0, 224(%rsp)
    movsd   %xmm0, %xmm2
    mulsd   40(%rsp), %xmm2
    addsd   48(%rsp), %xmm2
    movsd   %xmm2, 232(%rsp)      /* FR1 */
    movsd   %xmm0, %xmm2
    mulsd   16(%r9), %xmm2
    movsd   %xmm2, 240(%rsp)      /* FR2 */
    movsd   %xmm0, %xmm2
    mulsd   24(%r9), %xmm2
    movsd   %xmm2, 248(%rsp)      /* FR3 */
    movsd   176(%rsp), %xmm2      /* UR4 */
    addsd   48(%rsp), %xmm2       /* +pR */
    mulsd   40(%rsp), %xmm2       /* *uR */
    movsd   %xmm2, 256(%rsp)      /* FR4 */

    /* check hybrid && (shock[f] || shock[f+1]) */
    testq   %r14, %r14
    jz      .Lnothybrid

    movq    (%r13,%r15,8), %rax       /* shock[f] (index f corresponds to original index f-1, but
                                           per spec shock[f] used directly as array index matches
                                           the cell-centered indexing offset already baked into r13) */
    /* shock pointer: shock array has n+2 elements indexed 0..n+1 representing i=-1..n
       shock[f] in C code (0<=f<=n) refers directly to shock array index f (since shock already
       passed as pointer with shock[i+1] semantics documented, but spec's C pseudocode uses shock[f]　
       and shock[f+1] directly as array indices into the given pointer). */
    movq    8(%r13,%r15,8), %rdx      /* shock[f+1] */
    orq     %rdx, %rax
    jz      .Lnothybrid

    /* hybrid branch */
    movsd   72(%rsp), %xmm0   /* SL */
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe     .Lhyb_notSLpos
    /* SL > 0: F = FL */
    movsd   184(%rsp), %xmm0
    movsd   %xmm0, 0(%rbp)
    movsd   192(%rsp), %xmm0
    movsd   %xmm0, 8(%rbp)
    movsd   200(%rsp), %xmm0
    movsd   %xmm0, 16(%rbp)
    movsd   208(%rsp), %xmm0
    movsd   %xmm0, 24(%rbp)
    movsd   216(%rsp), %xmm0
    movsd   %xmm0, 32(%rbp)
    jmp     .Lnext

.Lhyb_notSLpos:
    movsd   80(%rsp), %xmm0   /* SR */
    xorpd   %xmm1, %xmm1
    ucomisd %xmm0, %xmm1      /* compare 0 < SR? use ucomisd SR,0 reversed: need SR<0 */
    /* We want: if SR < 0.0 */
    movsd   80(%rsp), %xmm0
    ucomisd %xmm1, %xmm0      /* xmm0(SR) vs xmm1(0) : flags for SR-0 */
    jae     .Lhyb_mid         /* if SR >= 0, go to middle case */
    /* SR < 0: F = FR */
    movsd   224(%rsp), %xmm0
    movsd   %xmm0, 0(%rbp)
    movsd   232(%rsp), %xmm0
    movsd   %xmm0, 8(%rbp)
    movsd   240(%rsp), %xmm0
    movsd   %xmm0, 16(%rbp)
    movsd   248(%rsp), %xmm0
    movsd   %xmm0, 24(%rbp)
    movsd   256(%rsp), %xmm0
    movsd   %xmm0, 32(%rbp)
    jmp     .Lnext

.Lhyb_mid:
    /* F[v] = (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
    movsd   80(%rsp), %xmm9    /* SR */
    movsd   72(%rsp), %xmm10   /* SL */
    movsd   %xmm9, %xmm11
    subsd   %xmm10, %xmm11     /* SR-SL */
    movsd   %xmm9, %xmm12
    mulsd   %xmm10, %xmm12     /* SR*SL */

    xorl    %ecx, %ecx
.Lhyb_vloop:
    movsd   104(%rsp,%rcx,8), %xmm0   /* UL[v] */
    movsd   144(%rsp,%rcx,8), %xmm1   /* UR[v] */
    movsd   184(%rsp,%rcx,8), %xmm2   /* FL[v] */
    movsd   224(%rsp,%rcx,8), %xmm3   /* FR[v] */

    movsd   %xmm1, %xmm4
    subsd   %xmm0, %xmm4        /* UR-UL */
    mulsd   %xmm12, %xmm4        /* SR*SL*(UR-UL) */

    movsd   %xmm9, %xmm5
    mulsd   %xmm2, %xmm5         /* SR*FL */
    movsd   %xmm10, %xmm6
    mulsd   %xmm3, %xmm6         /* SL*FR */
    subsd   %xmm6, %xmm5         /* SR*FL - SL*FR */
    addsd   %xmm4, %xmm5         /* + SR*SL*(UR-UL) */
    divsd   %xmm11, %xmm5        /* / (SR-SL) */
    movsd   %xmm5, (%rbp,%rcx,8)

    incq    %rcx
    cmpq    $5, %rcx
    jl      .Lhyb_vloop
    jmp     .Lnext

.Lnothybrid:
    movsd   72(%rsp), %xmm0   /* SL */
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jb      .Lneedqs
    /* SL >= 0: F = FL */
    movsd   184(%rsp), %xmm0
    movsd   %xmm0, 0(%rbp)
    movsd   192(%rsp), %xmm0
    movsd   %xmm0, 8(%rbp)
    movsd   200(%rsp), %xmm0
    movsd   %xmm0, 16(%rbp)
    movsd   208(%rsp), %xmm0
    movsd   %xmm0, 24(%rbp)
    movsd   216(%rsp), %xmm0
    movsd   %xmm0, 32(%rbp)
    jmp     .Lnext

.Lneedqs:
    /* qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR) /
            (rR*(SR-uR) - rL*(SL-uL)) */
    movsd   80(%rsp), %xmm0   /* SR */
    movsd   40(%rsp), %xmm1   /* uR */
    movsd   %xmm0, %xmm2
    subsd   %xmm1, %xmm2       /* SR-uR */
    movsd   %xmm2, 88(%rsp)    /* reuse slot: dR_term = SR-uR, call it tmpA */

    movsd   72(%rsp), %xmm3   /* SL */
    movsd   16(%rsp), %xmm4   /* uL */
    movsd   %xmm3, %xmm5
    subsd   %xmm4, %xmm5       /* SL-uL */
    movsd   %xmm5, 96(%rsp)    /* tmpB = SL-uL */

    movsd   32(%rsp), %xmm6   /* rR */
    mulsd   %xmm1, %xmm6       /* rR*uR */
    mulsd   88(%rsp), %xmm6    /* *(SR-uR) */

    movsd   8(%rsp), %xmm7    /* rL */
    mulsd   %xmm4, %xmm7       /* rL*uL */
    mulsd   96(%rsp), %xmm7    /* *(SL-uL) */

    subsd   %xmm7, %xmm6       /* num part1 */
    movsd   24(%rsp), %xmm8    /* pL */
    addsd   %xmm8, %xmm6
    movsd   48(%rsp), %xmm8    /* pR */
    subsd   %xmm8, %xmm6       /* numerator */

    movsd   32(%rsp), %xmm0    /* rR */
    mulsd   88(%rsp), %xmm0     /* rR*(SR-uR) */
    movsd   8(%rsp), %xmm1      /* rL */
    mulsd   96(%rsp), %xmm1      /* rL*(SL-uL) */
    subsd   %xmm1, %xmm0         /* denominator */

    divsd   %xmm0, %xmm6         /* qs */
    movsd   %xmm6, 264(%rsp)     /* qs */

    /* nL = SL-uL = tmpB (already at 96) ; dL = SL - qs */
    movsd   72(%rsp), %xmm0      /* SL */
    subsd   %xmm6, %xmm0         /* dL = SL-qs */
    movsd   %xmm0, 272(%rsp)     /* dL (uses newly added slot; ensure stack big enough) */

    /* nR = SR-uR = tmpA (at 88) ; dR = SR-qs */
    movsd   80(%rsp), %xmm1      /* SR */
    subsd   %xmm6, %xmm1         /* dR */
    /* store dR in a free slot: reuse 24(r8)? instead use additional stack area below */
    movsd   %xmm1, -8(%rsp)      /* dR, using red zone-like area below rsp (safe, we control frame) */

    /* ps = rL*nL*(qs-uL) + pL */
    movsd   %xmm6, %xmm2          /* qs */
    subsd   16(%rsp), %xmm2        /* qs-uL */
    mulsd   96(%rsp), %xmm2         /* *(nL) */
    mulsd   8(%rsp), %xmm2           /* *rL */
    addsd   24(%rsp), %xmm2          /* +pL */
    movsd   %xmm2, -16(%rsp)         /* ps */

    /* decide branch on qs */
    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm6    /* compare qs vs 0 */
    jb      .Lqsneg

    /* qs >= 0: S=SL, U=UL, FF=FL */
    /* US0 = UL0*nL/dL */
    movsd   104(%rsp), %xmm0   /* UL0 */
    mulsd   96(%rsp), %xmm0     /* *nL */
    divsd   272(%rsp), %xmm0    /* /dL */
    movsd   %xmm0, -24(%rsp)    /* US0 */
    /* US1 = US0*qs */
    movsd   %xmm0, %xmm1
    mulsd   264(%rsp), %xmm1
    movsd   %xmm1, -32(%rsp)    /* US1 */
    /* US2 = UL2*nL/dL */
    movsd   120(%rsp), %xmm0
    mulsd   96(%rsp), %xmm0
    divsd   272(%rsp), %xmm0
    movsd   %xmm0, -40(%rsp)    /* US2 */
    /* US3 = UL3*nL/dL */
    movsd   128(%rsp), %xmm0
    mulsd   96(%rsp), %xmm0
    divsd   272(%rsp), %xmm0
    movsd   %xmm0, -48(%rsp)    /* US3 */
    /* US4 = UL4*nL/dL + (ps*qs - pL*uL)/dL */
    movsd   136(%rsp), %xmm0
    mulsd   96(%rsp), %xmm0
    divsd   272(%rsp), %xmm0     /* UL4*nL/dL */
    movsd   -16(%rsp), %xmm1     /* ps */
    mulsd   264(%rsp), %xmm1     /* ps*qs */
    movsd   24(%rsp), %xmm2      /* pL */
    mulsd   16(%rsp), %xmm2      /* pL*uL */
    subsd   %xmm2, %xmm1         /* ps*qs - pL*uL */
    divsd   272(%rsp), %xmm1     /* /dL */
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -56(%rsp)     /* US4 */

    /* F = FL + SL*(US-UL) */
    movsd   72(%rsp), %xmm9     /* S = SL */
    xorl    %ecx, %ecx
.Lqs_pos_loop:
    movsd   -24(%rsp,%rcx,8), %xmm0   /* US[v] */
    movsd   104(%rsp,%rcx,8), %xmm1   /* UL[v] */
    subsd   %xmm1, %xmm0               /* US-UL */
    mulsd   %xmm9, %xmm0                /* S*(US-UL) */
    movsd   184(%rsp,%rcx,8), %xmm2    /* FL[v] */
    addsd   %xmm2, %xmm0
    movsd   %xmm0, (%rbp,%rcx,8)
    incq    %rcx
    cmpq    $5, %rcx
    jl      .Lqs_pos_loop
    jmp     .Lnext

.Lqsneg:
    movsd   80(%rsp), %xmm0   /* SR */
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jb      .LSRneg

    /* SR >= 0: S=SR, U=UR, FF=FR */
    movsd   144(%rsp), %xmm0   /* UR0 */
    mulsd   88(%rsp), %xmm0     /* *nR */
    divsd   -8(%rsp), %xmm0      /* /dR */
    movsd   %xmm0, -24(%rsp)    /* US0 */
    movsd   %xmm0, %xmm1
    mulsd   264(%rsp), %xmm1
    movsd   %xmm1, -32(%rsp)    /* US1 */
    movsd   160(%rsp), %xmm0    /* UR2 */
    mulsd   88(%rsp), %xmm0
    divsd   -8(%rsp), %xmm0
    movsd   %xmm0, -40(%rsp)    /* US2 */
    movsd   168(%rsp), %xmm0    /* UR3 */
    mulsd   88(%rsp), %xmm0
    divsd   -8(%rsp), %xmm0
    movsd   %xmm0, -48(%rsp)    /* US3 */
    movsd   176(%rsp), %xmm0    /* UR4 */
    mulsd   88(%rsp), %xmm0
    divsd   -8(%rsp), %xmm0      /* UR4*nR/dR */
    movsd   -16(%rsp), %xmm1     /* ps */
    mulsd   264(%rsp), %xmm1     /* ps*qs */
    movsd   48(%rsp), %xmm2      /* pR */
    mulsd   40(%rsp), %xmm2      /* pR*uR */
    subsd   %xmm2, %xmm1         /* ps*qs - pR*uR */
    divsd   -8(%rsp), %xmm1      /* /dR */
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -56(%rsp)     /* US4 */

    movsd   80(%rsp), %xmm9     /* S = SR */
    xorl    %ecx, %ecx
.Lqs_SR_loop:
    movsd   -24(%rsp,%rcx,8), %xmm0   /* US[v] */
    movsd   144(%rsp,%rcx,8), %xmm1   /* UR[v] */
    subsd   %xmm1, %xmm0
    mulsd   %xmm9, %xmm0
    movsd   224(%rsp,%rcx,8), %xmm2   /* FR[v] */
    addsd   %xmm2, %xmm0
    movsd   %xmm0, (%rbp,%rcx,8)
    incq    %rcx
    cmpq    $5, %rcx
    jl      .Lqs_SR_loop
    jmp     .Lnext

.LSRneg:
    /* F = FR */
    movsd   224(%rsp), %xmm0
    movsd   %xmm0, 0(%rbp)
    movsd   232(%rsp), %xmm0
    movsd   %xmm0, 8(%rbp)
    movsd   240(%rsp), %xmm0
    movsd   %xmm0, 16(%rbp)
    movsd   248(%rsp), %xmm0
    movsd   %xmm0, 24(%rbp)
    movsd   256(%rsp), %xmm0
    movsd   %xmm0, 32(%rbp)
    /* fallthrough to .Lnext */

.Lnext:
    incq    %r15
    jmp     .Lloop

.Ldone:
    add     $280, %rsp
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size spark_riemann, .-spark_riemann

    .section .rodata
    .align 8
.LC_half:
    .quad 0x3FE0000000000000   /* 0.5 */
