/* call-id: 618101
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny,
 *                    double *flux)
 *
 * rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid,
 * xmm0 = tiny, r9 = flux
 *
 * Scratch frame is addressed off %rsp (allocated BELOW the pushed
 * callee-saved registers), so the saved registers are never clobbered.
 *
 *   0(%rsp)  flux base pointer
 *   8(%rsp)  tiny
 *  16(%rsp)  rhoL   24 uL   32 vL   40 wL   48 pL   56 cL   64 EL
 *  72(%rsp)  rhoR   80 uR   88 vR   96 wR  104 pR  112 cR  120 ER
 * 128(%rsp)  SL    136 SR  144 NL  152 NR  160 qstar  168 pstar
 */
        .text
        .globl  spark_riemann
        .type   spark_riemann, @function

spark_riemann:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $256, %rsp
        and     $-32, %rsp              /* align; frame restored via %rbp */

        /* stash arguments */
        mov     %rdi, %r12              /* n */
        mov     %rsi, %r13              /* qm */
        mov     %rdx, %r14              /* qp */
        mov     %rcx, %r15              /* shock */
        mov     %r8,  %rbx              /* hybrid */
        mov     %r9,  0(%rsp)           /* flux */
        vmovsd  %xmm0, 8(%rsp)          /* tiny */

        xor     %r11, %r11              /* f = 0 */

.Lface_loop:
        /* ---- pointers to the two states ---------------------------------
         * L = qp + 56*f           (right face of cell f-1)
         * R = qm + 56*(f+1)       (left  face of cell f)
         */
        mov     %r11, %rax
        imul    $56, %rax, %rax
        lea     (%r14,%rax), %rsi       /* rsi -> L state */
        lea     56(%r13,%rax), %rdi     /* rdi -> R state */

        /* flux destination: flux + 40*f */
        mov     %r11, %rax
        imul    $40, %rax, %rax
        mov     0(%rsp), %rcx
        add     %rax, %rcx              /* rcx -> flux row */

        /* ---- load left state ---- */
        vmovsd    (%rsi), %xmm1         /* rhoL */
        vmovsd   8(%rsi), %xmm2         /* uL */
        vmovsd  16(%rsi), %xmm3         /* vL */
        vmovsd  24(%rsi), %xmm4         /* wL */
        vmovsd  32(%rsi), %xmm5         /* pL */
        vmovsd  40(%rsi), %xmm6         /* gammaL */
        vmovsd  48(%rsi), %xmm7         /* epsL */

        /* ---- validity test, left ---- */
        vmovsd  8(%rsp), %xmm0          /* tiny */
        vcmpltsd %xmm0, %xmm1, %xmm8    /* rhoL < tiny ? */
        vcmpltsd %xmm0, %xmm5, %xmm9    /* pL   < tiny ? */
        vorpd   %xmm9, %xmm8, %xmm8
        vmovmskpd %xmm8, %eax
        test    $1, %eax
        jne     .Lzero_flux

        /* store left state */
        vmovsd  %xmm1, 16(%rsp)         /* rhoL */
        vmovsd  %xmm2, 24(%rsp)         /* uL */
        vmovsd  %xmm3, 32(%rsp)         /* vL */
        vmovsd  %xmm4, 40(%rsp)         /* wL */
        vmovsd  %xmm5, 48(%rsp)         /* pL */

        /* cL = sqrt(gammaL*pL/rhoL) */
        vmulsd  %xmm5, %xmm6, %xmm8
        vdivsd  %xmm1, %xmm8, %xmm8
        vsqrtsd %xmm8, %xmm8, %xmm8
        vmovsd  %xmm8, 56(%rsp)         /* cL */

        /* EL = 0.5*rhoL*(uL^2+vL^2+wL^2) + epsL */
        vmulsd  %xmm2, %xmm2, %xmm9
        vmulsd  %xmm3, %xmm3, %xmm10
        vaddsd  %xmm10, %xmm9, %xmm9
        vmulsd  %xmm4, %xmm4, %xmm10
        vaddsd  %xmm10, %xmm9, %xmm9
        vmulsd  %xmm1, %xmm9, %xmm9
        vmulsd  .Lhalf(%rip), %xmm9, %xmm9
        vaddsd  %xmm7, %xmm9, %xmm9
        vmovsd  %xmm9, 64(%rsp)         /* EL */

        /* ---- load right state ---- */
        vmovsd    (%rdi), %xmm1         /* rhoR */
        vmovsd   8(%rdi), %xmm2         /* uR */
        vmovsd  16(%rdi), %xmm3         /* vR */
        vmovsd  24(%rdi), %xmm4         /* wR */
        vmovsd  32(%rdi), %xmm5         /* pR */
        vmovsd  40(%rdi), %xmm6         /* gammaR */
        vmovsd  48(%rdi), %xmm7         /* epsR */

        vmovsd  8(%rsp), %xmm0
        vcmpltsd %xmm0, %xmm1, %xmm8
        vcmpltsd %xmm0, %xmm5, %xmm9
        vorpd   %xmm9, %xmm8, %xmm8
        vmovmskpd %xmm8, %eax
        test    $1, %eax
        jne     .Lzero_flux

        vmovsd  %xmm1, 72(%rsp)         /* rhoR */
        vmovsd  %xmm2, 80(%rsp)         /* uR */
        vmovsd  %xmm3, 88(%rsp)         /* vR */
        vmovsd  %xmm4, 96(%rsp)         /* wR */
        vmovsd  %xmm5, 104(%rsp)        /* pR */

        vmulsd  %xmm5, %xmm6, %xmm8
        vdivsd  %xmm1, %xmm8, %xmm8
        vsqrtsd %xmm8, %xmm8, %xmm8
        vmovsd  %xmm8, 112(%rsp)        /* cR */

        vmulsd  %xmm2, %xmm2, %xmm9
        vmulsd  %xmm3, %xmm3, %xmm10
        vaddsd  %xmm10, %xmm9, %xmm9
        vmulsd  %xmm4, %xmm4, %xmm10
        vaddsd  %xmm10, %xmm9, %xmm9
        vmulsd  %xmm1, %xmm9, %xmm9
        vmulsd  .Lhalf(%rip), %xmm9, %xmm9
        vaddsd  %xmm7, %xmm9, %xmm9
        vmovsd  %xmm9, 120(%rsp)        /* ER */

        /* ---- wave speeds ----
         * SL = min(uL-cL, uR-cR), SR = max(uL+cL, uR+cR)
         */
        vmovsd  24(%rsp), %xmm2         /* uL */
        vmovsd  56(%rsp), %xmm3         /* cL */
        vmovsd  80(%rsp), %xmm4         /* uR */
        vmovsd  112(%rsp), %xmm5        /* cR */

        vsubsd  %xmm3, %xmm2, %xmm8     /* uL-cL */
        vsubsd  %xmm5, %xmm4, %xmm9     /* uR-cR */
        vminsd  %xmm9, %xmm8, %xmm8     /* SL */
        vmovsd  %xmm8, 128(%rsp)

        vaddsd  %xmm3, %xmm2, %xmm10    /* uL+cL */
        vaddsd  %xmm5, %xmm4, %xmm11    /* uR+cR */
        vmaxsd  %xmm11, %xmm10, %xmm10  /* SR */
        vmovsd  %xmm10, 136(%rsp)

        /* NL = SL - uL , NR = SR - uR */
        vsubsd  %xmm2, %xmm8, %xmm12    /* NL */
        vmovsd  %xmm12, 144(%rsp)
        vsubsd  %xmm4, %xmm10, %xmm13   /* NR */
        vmovsd  %xmm13, 152(%rsp)

        /* ---- select HLLE or HLLC ---- */
        test    %rbx, %rbx
        je      .Lhllc
        mov     (%r15,%r11,8), %rax     /* shock[f]   (cell f-1) */
        or      8(%r15,%r11,8), %rax    /* shock[f+1] (cell f)   */
        test    %rax, %rax
        jne     .Lhlle

/* ====================== HLLC ====================== */
.Lhllc:
        /* rl = rhoL*NL ; rr = rhoR*NR */
        vmovsd  16(%rsp), %xmm0         /* rhoL */
        vmulsd  %xmm12, %xmm0, %xmm14   /* rl = rhoL*NL */
        vmovsd  72(%rsp), %xmm1         /* rhoR */
        vmulsd  %xmm13, %xmm1, %xmm15   /* rr = rhoR*NR */

        /* qstar = (rr*uR - rl*uL + pL - pR) / (rr - rl) */
        vmulsd  80(%rsp), %xmm15, %xmm2    /* rr*uR */
        vmulsd  24(%rsp), %xmm14, %xmm3    /* rl*uL */
        vsubsd  %xmm3, %xmm2, %xmm2
        vaddsd  48(%rsp), %xmm2, %xmm2
        vsubsd  104(%rsp), %xmm2, %xmm2
        vsubsd  %xmm14, %xmm15, %xmm3      /* rr - rl */
        vdivsd  %xmm3, %xmm2, %xmm2        /* qstar */
        vmovsd  %xmm2, 160(%rsp)

        /* pstar = rl*(qstar - uL) + pL */
        vsubsd  24(%rsp), %xmm2, %xmm4
        vmulsd  %xmm14, %xmm4, %xmm4
        vaddsd  48(%rsp), %xmm4, %xmm4
        vmovsd  %xmm4, 168(%rsp)           /* pstar */

        /* branch on SL, qstar, SR */
        vxorpd  %xmm7, %xmm7, %xmm7
        vmovsd  128(%rsp), %xmm8           /* SL */
        vcmpltsd %xmm7, %xmm8, %xmm5       /* SL < 0 */
        vmovmskpd %xmm5, %eax
        test    $1, %eax
        je      .Lflux_FL                  /* SL >= 0 -> F_L */

        vcmpltsd %xmm7, %xmm2, %xmm5       /* qstar < 0 */
        vmovmskpd %xmm5, %eax
        test    $1, %eax
        jne     .Lhllc_right_side
        /* qstar >= 0 : F_L + SL*(U*_L - U_L) */
        jmp     .Lhllc_star_left

.Lhllc_right_side:
        vmovsd  136(%rsp), %xmm9           /* SR */
        vcmpltsd %xmm7, %xmm9, %xmm5       /* SR < 0 */
        vmovmskpd %xmm5, %eax
        test    $1, %eax
        jne     .Lflux_FR
        jmp     .Lhllc_star_right

/* ---- F_L ---- */
.Lflux_FL:
        vmovsd  16(%rsp), %xmm1         /* rho */
        vmovsd  24(%rsp), %xmm2         /* u */
        vmovsd  32(%rsp), %xmm3         /* v */
        vmovsd  40(%rsp), %xmm4         /* w */
        vmovsd  48(%rsp), %xmm5         /* p */
        vmovsd  64(%rsp), %xmm6         /* E */
        jmp     .Lemit_F

/* ---- F_R ---- */
.Lflux_FR:
        vmovsd  72(%rsp), %xmm1
        vmovsd  80(%rsp), %xmm2
        vmovsd  88(%rsp), %xmm3
        vmovsd  96(%rsp), %xmm4
        vmovsd  104(%rsp), %xmm5
        vmovsd  120(%rsp), %xmm6
        jmp     .Lemit_F

/* emit F(state in xmm1..xmm6) to (%rcx) */
.Lemit_F:
        vmulsd  %xmm2, %xmm1, %xmm8     /* rho*u = mass flux */
        vmovsd  %xmm8, (%rcx)
        vmulsd  %xmm2, %xmm8, %xmm9     /* rho*u*u */
        vaddsd  %xmm5, %xmm9, %xmm9
        vmovsd  %xmm9, 8(%rcx)
        vmulsd  %xmm3, %xmm8, %xmm9
        vmovsd  %xmm9, 16(%rcx)
        vmulsd  %xmm4, %xmm8, %xmm9
        vmovsd  %xmm9, 24(%rcx)
        vaddsd  %xmm5, %xmm6, %xmm9     /* E + p */
        vmulsd  %xmm2, %xmm9, %xmm9
        vmovsd  %xmm9, 32(%rcx)
        jmp     .Lnext_face

/* ---- F_L + SL*(U*_L - U_L) ---- */
.Lhllc_star_left:
        vmovsd  16(%rsp), %xmm1         /* rho */
        vmovsd  24(%rsp), %xmm2         /* u */
        vmovsd  32(%rsp), %xmm3         /* v */
        vmovsd  40(%rsp), %xmm4         /* w */
        vmovsd  48(%rsp), %xmm5         /* p */
        vmovsd  64(%rsp), %xmm6         /* E */
        vmovsd  128(%rsp), %xmm7        /* S = SL */
        vmovsd  144(%rsp), %xmm0        /* N = NL */
        jmp     .Lemit_star

/* ---- F_R + SR*(U*_R - U_R) ---- */
.Lhllc_star_right:
        vmovsd  72(%rsp), %xmm1
        vmovsd  80(%rsp), %xmm2
        vmovsd  88(%rsp), %xmm3
        vmovsd  96(%rsp), %xmm4
        vmovsd  104(%rsp), %xmm5
        vmovsd  120(%rsp), %xmm6
        vmovsd  136(%rsp), %xmm7        /* S = SR */
        vmovsd  152(%rsp), %xmm0        /* N = NR */
        /* fallthrough */

/*
 * state : rho=xmm1 u=xmm2 v=xmm3 w=xmm4 p=xmm5 E=xmm6
 * S = xmm7, N = xmm0, qstar at 160(%rsp), pstar at 168(%rsp)
 *
 * D   = S - qstar
 * k   = rho*N/D
 * U*  = (k, k*qstar, v*k, w*k, (E*N + pstar*qstar - p*u)/D)
 * U   = (rho, rho*u, rho*v, rho*w, E)
 * out = F + S*(U* - U)
 */
.Lemit_star:
        vmovsd  160(%rsp), %xmm10       /* qstar */
        vsubsd  %xmm10, %xmm7, %xmm11   /* D = S - qstar */

        vmulsd  %xmm0, %xmm1, %xmm12    /* rho*N */
        vdivsd  %xmm11, %xmm12, %xmm12  /* k = rho*N/D */

        vmulsd  %xmm2, %xmm1, %xmm13    /* rho*u */

        /* component 0 : rho*u + S*(k - rho) */
        vsubsd  %xmm1, %xmm12, %xmm14
        vmulsd  %xmm7, %xmm14, %xmm14
        vaddsd  %xmm13, %xmm14, %xmm14
        vmovsd  %xmm14, (%rcx)

        /* component 1 : rho*u*u + p + S*(k*qstar - rho*u) */
        vmulsd  %xmm10, %xmm12, %xmm14  /* k*qstar */
        vsubsd  %xmm13, %xmm14, %xmm14
        vmulsd  %xmm7, %xmm14, %xmm14
        vmulsd  %xmm2, %xmm13, %xmm15   /* rho*u*u */
        vaddsd  %xmm5, %xmm15, %xmm15
        vaddsd  %xmm15, %xmm14, %xmm14
        vmovsd  %xmm14, 8(%rcx)

        /* component 2 : rho*u*v + S*(v*k - rho*v) */
        vmulsd  %xmm3, %xmm12, %xmm14   /* v*k */
        vmulsd  %xmm3, %xmm1, %xmm15    /* rho*v */
        vsubsd  %xmm15, %xmm14, %xmm14
        vmulsd  %xmm7, %xmm14, %xmm14
        vmulsd  %xmm3, %xmm13, %xmm15   /* rho*u*v */
        vaddsd  %xmm15, %xmm14, %xmm14
        vmovsd  %xmm14, 16(%rcx)

        /* component 3 : rho*u*w + S*(w*k - rho*w) */
        vmulsd  %xmm4, %xmm12, %xmm14
        vmulsd  %xmm4, %xmm1, %xmm15
        vsubsd  %xmm15, %xmm14, %xmm14
        vmulsd  %xmm7, %xmm14, %xmm14
        vmulsd  %xmm4, %xmm13, %xmm15
        vaddsd  %xmm15, %xmm14, %xmm14
        vmovsd  %xmm14, 24(%rcx)

        /* component 4 :
         *   (E+p)*u + S*(((E*N + pstar*qstar - p*u)/D) - E)
         */
        vmulsd  %xmm0, %xmm6, %xmm14    /* E*N */
        vmovsd  168(%rsp), %xmm15       /* pstar */
        vmulsd  %xmm10, %xmm15, %xmm15  /* pstar*qstar */
        vaddsd  %xmm15, %xmm14, %xmm14
        vmulsd  %xmm2, %xmm5, %xmm15    /* p*u */
        vsubsd  %xmm15, %xmm14, %xmm14
        vdivsd  %xmm11, %xmm14, %xmm14  /* E* */
        vsubsd  %xmm6, %xmm14, %xmm14
        vmulsd  %xmm7, %xmm14, %xmm14
        vaddsd  %xmm5, %xmm6, %xmm15
        vmulsd  %xmm2, %xmm15, %xmm15   /* (E+p)*u */
        vaddsd  %xmm15, %xmm14, %xmm14
        vmovsd  %xmm14, 32(%rcx)
        jmp     .Lnext_face

/* ====================== HLLE ====================== */
.Lhlle:
        vxorpd  %xmm7, %xmm7, %xmm7
        vmovsd  128(%rsp), %xmm8        /* SL */
        vcmpltsd %xmm8, %xmm7, %xmm5    /* 0 < SL */
        vmovmskpd %xmm5, %eax
        test    $1, %eax
        jne     .Lflux_FL

        vmovsd  136(%rsp), %xmm9        /* SR */
        vcmpltsd %xmm7, %xmm9, %xmm5    /* SR < 0 */
        vmovmskpd %xmm5, %eax
        test    $1, %eax
        jne     .Lflux_FR

        /* (SR*FL - SL*FR + SR*SL*(UR - UL)) / (SR - SL) */
        vsubsd  %xmm8, %xmm9, %xmm6     /* SR - SL */
        vmulsd  %xmm9, %xmm8, %xmm10    /* SR*SL */

        /* --- component 0: FL=rhoL*uL, FR=rhoR*uR, U=rho --- */
        vmovsd  16(%rsp), %xmm1         /* rhoL */
        vmovsd  24(%rsp), %xmm2         /* uL */
        vmovsd  72(%rsp), %xmm3         /* rhoR */
        vmovsd  80(%rsp), %xmm4         /* uR */
        vmulsd  %xmm2, %xmm1, %xmm11    /* mL = rhoL*uL */
        vmulsd  %xmm4, %xmm3, %xmm12    /* mR = rhoR*uR */

        vmulsd  %xmm9, %xmm11, %xmm13   /* SR*FL */
        vmulsd  %xmm8, %xmm12, %xmm14   /* SL*FR */
        vsubsd  %xmm14, %xmm13, %xmm13
        vsubsd  %xmm1, %xmm3, %xmm15    /* rhoR - rhoL */
        vmulsd  %xmm10, %xmm15, %xmm15
        vaddsd  %xmm15, %xmm13, %xmm13
        vdivsd  %xmm6, %xmm13, %xmm13
        vmovsd  %xmm13, (%rcx)

        /* --- component 1: F = rho*u*u + p, U = rho*u --- */
        vmulsd  %xmm2, %xmm11, %xmm0    /* FL = mL*uL */
        vaddsd  48(%rsp), %xmm0, %xmm0
        vmulsd  %xmm4, %xmm12, %xmm5    /* FR = mR*uR */
        vaddsd  104(%rsp), %xmm5, %xmm5
        vmulsd  %xmm9, %xmm0, %xmm13
        vmulsd  %xmm8, %xmm5, %xmm14
        vsubsd  %xmm14, %xmm13, %xmm13
        vsubsd  %xmm11, %xmm12, %xmm15  /* mR - mL */
        vmulsd  %xmm10, %xmm15, %xmm15
        vaddsd  %xmm15, %xmm13, %xmm13
        vdivsd  %xmm6, %xmm13, %xmm13
        vmovsd  %xmm13, 8(%rcx)

        /* --- component 2: F = rho*u*v, U = rho*v --- */
        vmovsd  32(%rsp), %xmm0         /* vL */
        vmovsd  88(%rsp), %xmm5         /* vR */
        vmulsd  %xmm0, %xmm11, %xmm13   /* FL */
        vmulsd  %xmm5, %xmm12, %xmm14   /* FR */
        vmulsd  %xmm9, %xmm13, %xmm13
        vmulsd  %xmm8, %xmm14, %xmm14
        vsubsd  %xmm14, %xmm13, %xmm13
        vmulsd  %xmm3, %xmm5, %xmm15    /* rhoR*vR */
        vmulsd  %xmm1, %xmm0, %xmm0     /* rhoL*vL */
        vsubsd  %xmm0, %xmm15, %xmm15
        vmulsd  %xmm10, %xmm15, %xmm15
        vaddsd  %xmm15, %xmm13, %xmm13
        vdivsd  %xmm6, %xmm13, %xmm13
        vmovsd  %xmm13, 16(%rcx)

        /* --- component 3: F = rho*u*w, U = rho*w --- */
        vmovsd  40(%rsp), %xmm0         /* wL */
        vmovsd  96(%rsp), %xmm5         /* wR */
        vmulsd  %xmm0, %xmm11, %xmm13
        vmulsd  %xmm5, %xmm12, %xmm14
        vmulsd  %xmm9, %xmm13, %xmm13
        vmulsd  %xmm8, %xmm14, %xmm14
        vsubsd  %xmm14, %xmm13, %xmm13
        vmulsd  %xmm3, %xmm5, %xmm15
        vmulsd  %xmm1, %xmm0, %xmm0
        vsubsd  %xmm0, %xmm15, %xmm15
        vmulsd  %xmm10, %xmm15, %xmm15
        vaddsd  %xmm15, %xmm13, %xmm13
        vdivsd  %xmm6, %xmm13, %xmm13
        vmovsd  %xmm13, 24(%rcx)

        /* --- component 4: F = (E+p)*u, U = E --- */
        vmovsd  64(%rsp), %xmm0         /* EL */
        vmovsd  120(%rsp), %xmm5        /* ER */
        vaddsd  48(%rsp), %xmm0, %xmm13
        vmulsd  %xmm2, %xmm13, %xmm13   /* FL */
        vaddsd  104(%rsp), %xmm5, %xmm14
        vmulsd  %xmm4, %xmm14, %xmm14   /* FR */
        vmulsd  %xmm9, %xmm13, %xmm13
        vmulsd  %xmm8, %xmm14, %xmm14
        vsubsd  %xmm14, %xmm13, %xmm13
        vsubsd  %xmm0, %xmm5, %xmm15    /* ER - EL */
        vmulsd  %xmm10, %xmm15, %xmm15
        vaddsd  %xmm15, %xmm13, %xmm13
        vdivsd  %xmm6, %xmm13, %xmm13
        vmovsd  %xmm13, 32(%rcx)
        jmp     .Lnext_face

/* ====================== zero flux ====================== */
.Lzero_flux:
        vxorpd  %xmm0, %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx)
        vmovsd  %xmm0, 8(%rcx)
        vmovsd  %xmm0, 16(%rcx)
        vmovsd  %xmm0, 24(%rcx)
        vmovsd  %xmm0, 32(%rcx)

.Lnext_face:
        inc     %r11
        cmp     %r12, %r11
        jle     .Lface_loop

        lea     -40(%rbp), %rsp         /* undo alignment + frame */
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size   spark_riemann, .-spark_riemann

        .section .rodata
        .align  8
.Lhalf:
        .quad   0x3fe0000000000000      /* 0.5 */

        .section .note.GNU-stack,"",@progbits
