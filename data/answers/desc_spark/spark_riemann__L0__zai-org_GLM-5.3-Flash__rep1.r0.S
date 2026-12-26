/* spark_riemann - HLLC Riemann flux for the compressible Euler equations.
 *
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny,
 *                    double *flux)
 *
 * System V AMD64 ABI:
 *   rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid,
 *   xmm0 = tiny, r9 = flux
 *
 * GNU assembler, AT&T syntax.  Uses AVX (128-bit) scalar only.
 */

        .text
        .globl  spark_riemann
        .type   spark_riemann, @function

        .section .rodata
        .align 8
.Lhalf: .double 0.5
        .text

spark_riemann:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $296, %rsp

        /* save arguments */
        vmovsd  %xmm0, 280(%rsp)        /* tiny                       */
        mov     %rdx, %rbx              /* rbx = qp   (L-state base)  */
        mov     %rsi, %r13
        add     $56, %r13               /* r13 = qm+56 (R-state base) */
        mov     %r9, %r12               /* r12 = flux                 */
        mov     %rdi, %r14              /* r14 = n                    */
        mov     %r8, %rbp               /* rbp = hybrid               */
        xor     %r15, %r15              /* r15 = f  (rcx = shock ptr) */
        vmovsd  .Lhalf(%rip), %xmm0
        vmovsd  %xmm0, 272(%rsp)        /* 0.5 constant               */

/*
 * Stack layout (offsets from %rsp), 5 doubles each:
 *   UL   0..39    UR  40..79    FL  80..119   FR  120..159  US 160..199
 *   nL 200, nR 208, dL 216, dR 224, ps 232, pn 240, qs 248,
 *   num 256, den 264, half 272, tiny 280
 */
.Lloop:
/* ---------------- tiny magnitude check ---------------- */
        vmovsd  (%rbx), %xmm0           /* rL */
        vmovsd  (%r13), %xmm1           /* rR */
        vmovsd  32(%rbx), %xmm2         /* pL */
        vmovsd  32(%r13), %xmm3         /* pR */
        vmovsd  280(%rsp), %xmm4        /* tiny */
        vpxor   %xmm5, %xmm5, %xmm5     /* 0.0 */

        vcomisd %xmm4, %xmm0            /* rL < tiny ? */
        jae     .Lchk2
        vcomisd %xmm5, %xmm0            /* rL > 0 ? */
        ja      .Lzeroflux
.Lchk2:
        vcomisd %xmm4, %xmm1
        jae     .Lchk3
        vcomisd %xmm5, %xmm1
        ja      .Lzeroflux
.Lchk3:
        vcomisd %xmm4, %xmm2
        jae     .Lchk4
        vcomisd %xmm5, %xmm2
        ja      .Lzeroflux
.Lchk4:
        vcomisd %xmm4, %xmm3
        jae     .Lchkdone
        vcomisd %xmm5, %xmm3
        ja      .Lzeroflux
.Lchkdone:

/* ---------------- sound speeds ---------------- */
        vmovsd  40(%rbx), %xmm0         /* gammaL */
        vmulsd  32(%rbx), %xmm0, %xmm0  /* gammaL*pL */
        vdivsd  (%rbx), %xmm0, %xmm0    /* / rL */
        vsqrtsd %xmm0, %xmm0, %xmm0     /* cL */

        vmovsd  40(%r13), %xmm1
        vmulsd  32(%r13), %xmm1, %xmm1
        vdivsd  (%r13), %xmm1, %xmm1
        vsqrtsd %xmm1, %xmm1, %xmm1     /* cR */

/* ---------------- SL, SR ---------------- */
        vmovsd  8(%rbx), %xmm2          /* uL */
        vmovsd  8(%r13), %xmm3          /* uR */
        vsubsd  %xmm0, %xmm2, %xmm4     /* uL - cL */
        vaddsd  %xmm0, %xmm2, %xmm2     /* uL + cL */
        vmovsd  8(%r13), %xmm0          /* reload uR (cL dead) */
        vsubsd  %xmm1, %xmm3, %xmm3     /* uR - cR */
        vaddsd  %xmm1, %xmm0, %xmm0     /* uR + cR */
        vminsd  %xmm3, %xmm4, %xmm4     /* SL = min(uL-cL, uR-cR) */
        vmaxsd  %xmm0, %xmm2, %xmm5     /* SR = max(uL+cL, uR+cR) */

/* ---------------- UL ---------------- */
        vmovsd  (%rbx), %xmm0           /* rL */
        vmovsd  %xmm0, (%rsp)           /* UL[0] */
        vmulsd  8(%rbx), %xmm0, %xmm1
        vmovsd  %xmm1, 8(%rsp)          /* UL[1] */
        vmulsd  16(%rbx), %xmm0, %xmm1
        vmovsd  %xmm1, 16(%rsp)         /* UL[2] */
        vmulsd  24(%rbx), %xmm0, %xmm1
        vmovsd  %xmm1, 24(%rsp)         /* UL[3] */
        vmovsd  8(%rbx), %xmm1
        vmulsd  %xmm1, %xmm1, %xmm1
        vmovsd  16(%rbx), %xmm2
        vmulsd  %xmm2, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        vmovsd  24(%rbx), %xmm2
        vmulsd  %xmm2, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1     /* u2L */
        vmulsd  %xmm0, %xmm1, %xmm1     /* rL*u2L */
        vmulsd  272(%rsp), %xmm1, %xmm1 /* *0.5 */
        vaddsd  48(%rbx), %xmm1, %xmm1  /* + rhoeL */
        vmovsd  %xmm1, 32(%rsp)         /* UL[4] */

/* ---------------- UR ---------------- */
        vmovsd  (%r13), %xmm0           /* rR */
        vmovsd  %xmm0, 40(%rsp)         /* UR[0] */
        vmulsd  8(%r13), %xmm0, %xmm1
        vmovsd  %xmm1, 48(%rsp)         /* UR[1] */
        vmulsd  16(%r13), %xmm0, %xmm1
        vmovsd  %xmm1, 56(%rsp)         /* UR[2] */
        vmulsd  24(%r13), %xmm0, %xmm1
        vmovsd  %xmm1, 64(%rsp)         /* UR[3] */
        vmovsd  8(%r13), %xmm1
        vmulsd  %xmm1, %xmm1, %xmm1
        vmovsd  16(%r13), %xmm2
        vmulsd  %xmm2, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        vmovsd  24(%r13), %xmm2
        vmulsd  %xmm2, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1     /* u2R */
        vmulsd  %xmm0, %xmm1, %xmm1
        vmulsd  272(%rsp), %xmm1, %xmm1
        vaddsd  48(%r13), %xmm1, %xmm1
        vmovsd  %xmm1, 72(%rsp)         /* UR[4] */

/* ---------------- FL ---------------- */
        vmovsd  (%rbx), %xmm0           /* rL */
        vmulsd  8(%rbx), %xmm0, %xmm1   /* FL[0] = rL*uL */
        vmovsd  %xmm1, 80(%rsp)
        vmulsd  8(%rbx), %xmm1, %xmm2   /* FL[0]*uL */
        vaddsd  32(%rbx), %xmm2, %xmm2  /* + pL */
        vmovsd  %xmm2, 88(%rsp)         /* FL[1] */
        vmulsd  16(%rbx), %xmm1, %xmm2
        vmovsd  %xmm2, 96(%rsp)         /* FL[2] */
        vmulsd  24(%rbx), %xmm1, %xmm2
        vmovsd  %xmm2, 104(%rsp)        /* FL[3] */
        vmovsd  32(%rsp), %xmm3         /* UL[4] */
        vaddsd  32(%rbx), %xmm3, %xmm3
        vmulsd  8(%rbx), %xmm3, %xmm3
        vmovsd  %xmm3, 112(%rsp)        /* FL[4] */

/* ---------------- FR ---------------- */
        vmovsd  (%r13), %xmm0           /* rR */
        vmulsd  8(%r13), %xmm0, %xmm1   /* FR[0] */
        vmovsd  %xmm1, 120(%rsp)
        vmulsd  8(%r13), %xmm1, %xmm2
        vaddsd  32(%r13), %xmm2, %xmm2
        vmovsd  %xmm2, 128(%rsp)        /* FR[1] */
        vmulsd  16(%r13), %xmm1, %xmm2
        vmovsd  %xmm2, 136(%rsp)        /* FR[2] */
        vmulsd  24(%r13), %xmm1, %xmm2
        vmovsd  %xmm2, 144(%rsp)        /* FR[3] */
        vmovsd  72(%rsp), %xmm3         /* UR[4] */
        vaddsd  32(%r13), %xmm3, %xmm3
        vmulsd  8(%r13), %xmm3, %xmm3
        vmovsd  %xmm3, 152(%rsp)        /* FR[4] */

/* ---------------- hybrid / shock test ---------------- */
        test    %rbp, %rbp
        jz      .Lnonhybrid
        mov     (%rcx), %rax            /* shock[f] */
        or      8(%rcx), %rax           /* | shock[f+1] */
        jz      .Lnonhybrid

        vpxor   %xmm0, %xmm0, %xmm0
        vcomisd %xmm0, %xmm4            /* SL > 0 ? */
        ja      .LcopyFL
        vcomisd %xmm0, %xmm5            /* SR < 0 ? */
        jb      .LcopyFR

        /* F[v] = (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
        vsubsd  %xmm4, %xmm5, %xmm0     /* denom = SR - SL */
        vmulsd  %xmm4, %xmm5, %xmm1     /* k = SR*SL */
        /* v = 0 */
        vmulsd  80(%rsp), %xmm5, %xmm2
        vmulsd  120(%rsp), %xmm4, %xmm3
        vsubsd  %xmm3, %xmm2, %xmm2
        vmovsd  40(%rsp), %xmm3
        vsubsd  (%rsp), %xmm3, %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vdivsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%r12)
        /* v = 1 */
        vmulsd  88(%rsp), %xmm5, %xmm2
        vmulsd  128(%rsp), %xmm4, %xmm3
        vsubsd  %xmm3, %xmm2, %xmm2
        vmovsd  48(%rsp), %xmm3
        vsubsd  8(%rsp), %xmm3, %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vdivsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, 8(%r12)
        /* v = 2 */
        vmulsd  96(%rsp), %xmm5, %xmm2
        vmulsd  136(%rsp), %xmm4, %xmm3
        vsubsd  %xmm3, %xmm2, %xmm2
        vmovsd  56(%rsp), %xmm3
        vsubsd  16(%rsp), %xmm3, %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vdivsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, 16(%r12)
        /* v = 3 */
        vmulsd  104(%rsp), %xmm5, %xmm2
        vmulsd  144(%rsp), %xmm4, %xmm3
        vsubsd  %xmm3, %xmm2, %xmm2
        vmovsd  64(%rsp), %xmm3
        vsubsd  24(%rsp), %xmm3, %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vdivsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, 24(%r12)
        /* v = 4 */
        vmulsd  112(%rsp), %xmm5, %xmm2
        vmulsd  152(%rsp), %xmm4, %xmm3
        vsubsd  %xmm3, %xmm2, %xmm2
        vmovsd  72(%rsp), %xmm3
        vsubsd  32(%rsp), %xmm3, %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vdivsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, 32(%r12)
        jmp     .Lnext

.LcopyFL:
        vmovups 80(%rsp), %xmm0
        vmovups %xmm0, (%r12)
        vmovups 96(%rsp), %xmm0
        vmovups %xmm0, 16(%r12)
        vmovsd  112(%rsp), %xmm0
        vmovsd  %xmm0, 32(%r12)
        jmp     .Lnext

.LcopyFR:
        vmovups 120(%rsp), %xmm0
        vmovups %xmm0, (%r12)
        vmovups 136(%rsp), %xmm0
        vmovups %xmm0, 16(%r12)
        vmovsd  152(%rsp), %xmm0
        vmovsd  %xmm0, 32(%r12)
        jmp     .Lnext

/* ---------------- non-hybrid HLLC ---------------- */
.Lnonhybrid:
        vpxor   %xmm0, %xmm0, %xmm0
        vcomisd %xmm0, %xmm4            /* SL >= 0 ? */
        jae     .LcopyFL

        /* qs numerator / denominator */
        vmovsd  (%r13), %xmm0           /* rR */
        vmovsd  8(%r13), %xmm1          /* uR */
        vsubsd  %xmm1, %xmm5, %xmm2     /* nR = SR - uR */
        vmovsd  %xmm2, 208(%rsp)
        vmulsd  %xmm1, %xmm0, %xmm3     /* rR*uR */
        vmulsd  %xmm2, %xmm3, %xmm3     /* rR*uR*nR */
        vmovsd  %xmm3, 256(%rsp)        /* num = rR*uR*nR */
        vmulsd  %xmm2, %xmm0, %xmm0     /* rR*nR */
        vmovsd  %xmm0, 264(%rsp)        /* den = rR*nR */

        vmovsd  (%rbx), %xmm0           /* rL */
        vmovsd  8(%rbx), %xmm1          /* uL */
        vsubsd  %xmm1, %xmm4, %xmm2     /* nL = SL - uL */
        vmovsd  %xmm2, 200(%rsp)
        vmulsd  %xmm1, %xmm0, %xmm3     /* rL*uL */
        vmulsd  %xmm2, %xmm3, %xmm3     /* rL*uL*nL */
        vmulsd  %xmm2, %xmm0, %xmm0     /* rL*nL */
        vmovsd  %xmm0, 240(%rsp)        /* pn */

        vmovsd  256(%rsp), %xmm1        /* num */
        vsubsd  %xmm3, %xmm1, %xmm1     /* num -= rL*uL*nL */
        vaddsd  32(%rbx), %xmm1, %xmm1  /* + pL */
        vsubsd  32(%r13), %xmm1, %xmm1  /* - pR */
        vmovsd  %xmm1, 256(%rsp)
        vmovsd  264(%rsp), %xmm0        /* den */
        vsubsd  240(%rsp), %xmm0, %xmm0 /* den -= rL*nL */
        vdivsd  %xmm0, %xmm1, %xmm0     /* qs = num/den */
        vmovsd  %xmm0, 248(%rsp)

        /* dL, dR, ps */
        vsubsd  %xmm0, %xmm4, %xmm1     /* dL = SL - qs */
        vmovsd  %xmm1, 216(%rsp)
        vsubsd  %xmm0, %xmm5, %xmm2     /* dR = SR - qs */
        vmovsd  %xmm2, 224(%rsp)
        vsubsd  8(%rbx), %xmm0, %xmm1   /* qs - uL */
        vmulsd  240(%rsp), %xmm1, %xmm1 /* * (rL*nL) */
        vaddsd  32(%rbx), %xmm1, %xmm1  /* + pL */
        vmovsd  %xmm1, 232(%rsp)        /* ps */

        vpxor   %xmm2, %xmm2, %xmm2
        vcomisd %xmm2, %xmm0            /* qs >= 0 ? */
        jae     .Lleftbranch
        vcomisd %xmm2, %xmm5            /* SR >= 0 ? */
        jae     .Lrightbranch
        jmp     .LcopyFR

/* --- star region, qs >= 0: S=SL, U=UL, FF=FL --- */
.Lleftbranch:
        vmovsd  248(%rsp), %xmm0        /* qs */
        vmovsd  200(%rsp), %xmm1        /* nL */
        vmovsd  216(%rsp), %xmm2        /* dL */
        vmovsd  240(%rsp), %xmm3        /* pn = rL*nL */
        vdivsd  %xmm2, %xmm3, %xmm3     /* US[0] */
        vmovsd  %xmm3, 160(%rsp)
        vmulsd  %xmm0, %xmm3, %xmm3     /* US[1] = US[0]*qs */
        vmovsd  %xmm3, 168(%rsp)
        vmovsd  16(%rsp), %xmm3         /* UL[2] */
        vmulsd  %xmm1, %xmm3, %xmm3
        vdivsd  %xmm2, %xmm3, %xmm3
        vmovsd  %xmm3, 176(%rsp)        /* US[2] */
        vmovsd  24(%rsp), %xmm3         /* UL[3] */
        vmulsd  %xmm1, %xmm3, %xmm3
        vdivsd  %xmm2, %xmm3, %xmm3
        vmovsd  %xmm3, 184(%rsp)        /* US[3] */
        vmovsd  32(%rsp), %xmm3         /* UL[4] */
        vmulsd  %xmm1, %xmm3, %xmm3
        vdivsd  %xmm2, %xmm3, %xmm3     /* term 1 */
        vmovsd  232(%rsp), %xmm5        /* ps */
        vmulsd  %xmm0, %xmm5, %xmm5     /* ps*qs */
        vmovsd  32(%rbx), %xmm0         /* pL */
        vmulsd  8(%rbx), %xmm0, %xmm0   /* pL*uL */
        vsubsd  %xmm0, %xmm5, %xmm5
        vdivsd  %xmm2, %xmm5, %xmm5     /* term 2 */
        vaddsd  %xmm5, %xmm3, %xmm3
        vmovsd  %xmm3, 192(%rsp)        /* US[4] */
        /* F[v] = FL[v] + SL*(US[v] - UL[v]) */
        vmovsd  160(%rsp), %xmm0
        vsubsd  (%rsp), %xmm0, %xmm0
        vmulsd  %xmm4, %xmm0, %xmm0
        vaddsd  80(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, (%r12)
        vmovsd  168(%rsp), %xmm0
        vsubsd  8(%rsp), %xmm0, %xmm0
        vmulsd  %xmm4, %xmm0, %xmm0
        vaddsd  88(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, 8(%r12)
        vmovsd  176(%rsp), %xmm0
        vsubsd  16(%rsp), %xmm0, %xmm0
        vmulsd  %xmm4, %xmm0, %xmm0
        vaddsd  96(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, 16(%r12)
        vmovsd  184(%rsp), %xmm0
        vsubsd  24(%rsp), %xmm0, %xmm0
        vmulsd  %xmm4, %xmm0, %xmm0
        vaddsd  104(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, 24(%r12)
        vmovsd  192(%rsp), %xmm0
        vsubsd  32(%rsp), %xmm0, %xmm0
        vmulsd  %xmm4, %xmm0, %xmm0
        vaddsd  112(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, 32(%r12)
        jmp     .Lnext

/* --- star region, qs < 0 && SR >= 0: S=SR, U=UR, FF=FR --- */
.Lrightbranch:
        vmovsd  248(%rsp), %xmm0        /* qs */
        vmovsd  208(%rsp), %xmm1        /* nR */
        vmovsd  224(%rsp), %xmm2        /* dR */
        vmovsd  40(%rsp), %xmm3         /* UR[0] = rR */
        vmulsd  %xmm1, %xmm3, %xmm3
        vdivsd  %xmm2, %xmm3, %xmm3     /* US[0] */
        vmovsd  %xmm3, 160(%rsp)
        vmulsd  %xmm0, %xmm3, %xmm3     /* US[1] */
        vmovsd  %xmm3, 168(%rsp)
        vmovsd  56(%rsp), %xmm3         /* UR[2] */
        vmulsd  %xmm1, %xmm3, %xmm3
        vdivsd  %xmm2, %xmm3, %xmm3
        vmovsd  %xmm3, 176(%rsp)        /* US[2] */
        vmovsd  64(%rsp), %xmm3         /* UR[3] */
        vmulsd  %xmm1, %xmm3, %xmm3
        vdivsd  %xmm2, %xmm3, %xmm3
        vmovsd  %xmm3, 184(%rsp)        /* US[3] */
        vmovsd  72(%rsp), %xmm3         /* UR[4] */
        vmulsd  %xmm1, %xmm3, %xmm3
        vdivsd  %xmm2, %xmm3, %xmm3     /* term 1 */
        vmovsd  232(%rsp), %xmm4        /* ps */
        vmulsd  %xmm0, %xmm4, %xmm4     /* ps*qs */
        vmovsd  32(%r13), %xmm0         /* pR */
        vmulsd  8(%r13), %xmm0, %xmm0   /* pR*uR */
        vsubsd  %xmm0, %xmm4, %xmm4
        vdivsd  %xmm2, %xmm4, %xmm4     /* term 2 */
        vaddsd  %xmm4, %xmm3, %xmm3
        vmovsd  %xmm3, 192(%rsp)        /* US[4] */
        /* F[v] = FR[v] + SR*(US[v] - UR[v]) */
        vmovsd  160(%rsp), %xmm0
        vsubsd  40(%rsp), %xmm0, %xmm0
        vmulsd  %xmm5, %xmm0, %xmm0
        vaddsd  120(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, (%r12)
        vmovsd  168(%rsp), %xmm0
        vsubsd  48(%rsp), %xmm0, %xmm0
        vmulsd  %xmm5, %xmm0, %xmm0
        vaddsd  128(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, 8(%r12)
        vmovsd  176(%rsp), %xmm0
        vsubsd  56(%rsp), %xmm0, %xmm0
        vmulsd  %xmm5, %xmm0, %xmm0
        vaddsd  136(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, 16(%r12)
        vmovsd  184(%rsp), %xmm0
        vsubsd  64(%rsp), %xmm0, %xmm0
        vmulsd  %xmm5, %xmm0, %xmm0
        vaddsd  144(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, 24(%r12)
        vmovsd  192(%rsp), %xmm0
        vsubsd  72(%rsp), %xmm0, %xmm0
        vmulsd  %xmm5, %xmm0, %xmm0
        vaddsd  152(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, 32(%r12)
        jmp     .Lnext

/* ---------------- degenerate states: zero flux ---------------- */
.Lzeroflux:
        vpxor   %xmm0, %xmm0, %xmm0
        vmovups %xmm0, (%r12)
        vmovups %xmm0, 16(%r12)
        vmovsd  %xmm0, 32(%r12)

/* ---------------- advance to next face ---------------- */
.Lnext:
        add     $56, %rbx
        add     $56, %r13
        add     $40, %r12
        add     $8, %rcx
        inc     %r15
        cmp     %r14, %r15              /* f <= n ? */
        jle     .Lloop

        add     $296, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   spark_riemann, .-spark_riemann
        .section .note.GNU-stack,"",@progbits
