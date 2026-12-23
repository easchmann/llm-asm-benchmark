/* call-id: 079928
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny,
 *                    double *flux)
 *
 * rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid,
 * xmm0 = tiny, r9 = flux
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
        sub     $200, %rsp

        /* stash arguments */
        mov     %rdi, %r12          /* n */
        mov     %rsi, %r13          /* qm */
        mov     %rdx, %r14          /* qp */
        mov     %rcx, %r15          /* shock */
        mov     %r8,  %rbx          /* hybrid */
        mov     %r9,  %r10
        mov     %r10, -8(%rbp)      /* flux pointer saved on stack slot */
        vmovsd  %xmm0, -16(%rbp)    /* tiny */

        xor     %r11, %r11          /* f = 0 */

.Lface_loop:
        /* ---- pointers to the two states ---------------------------------
         * L = qp + 56*f           (cell f-1, right face of cell f-1)
         * R = qm + 56*(f+1)       (cell f,   left face of cell f)
         */
        mov     %r11, %rax
        imul    $56, %rax, %rax
        lea     (%r14,%rax), %rsi       /* rsi -> L state */
        lea     56(%r13,%rax), %rdi     /* rdi -> R state */

        /* flux destination: flux + 40*f */
        mov     %r11, %rax
        imul    $40, %rax, %rax
        mov     -8(%rbp), %rcx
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
        vmovsd  -16(%rbp), %xmm0        /* tiny */
        vcmpltsd %xmm0, %xmm1, %xmm8    /* rhoL < tiny ? */
        vcmpltsd %xmm0, %xmm5, %xmm9    /* pL  < tiny ? */
        vorpd   %xmm9, %xmm8, %xmm8
        vmovmskpd %xmm8, %eax
        test    $1, %eax
        jne     .Lzero_flux

        /* store left state */
        vmovsd  %xmm1, -24(%rbp)        /* rhoL */
        vmovsd  %xmm2, -32(%rbp)        /* uL */
        vmovsd  %xmm3, -40(%rbp)        /* vL */
        vmovsd  %xmm4, -48(%rbp)        /* wL */
        vmovsd  %xmm5, -56(%rbp)        /* pL */

        /* cL = sqrt(gammaL*pL/rhoL) */
        vmulsd  %xmm5, %xmm6, %xmm8
        vdivsd  %xmm1, %xmm8, %xmm8
        vsqrtsd %xmm8, %xmm8, %xmm8
        vmovsd  %xmm8, -64(%rbp)        /* cL */

        /* EL = 0.5*rhoL*(uL^2+vL^2+wL^2) + epsL */
        vmulsd  %xmm2, %xmm2, %xmm9
        vmulsd  %xmm3, %xmm3, %xmm10
        vaddsd  %xmm10, %xmm9, %xmm9
        vmulsd  %xmm4, %xmm4, %xmm10
        vaddsd  %xmm10, %xmm9, %xmm9
        vmulsd  %xmm1, %xmm9, %xmm9
        vmulsd  .Lhalf(%rip), %xmm9, %xmm9
        vaddsd  %xmm7, %xmm9, %xmm9
        vmovsd  %xmm9, -72(%rbp)        /* EL */

        /* ---- load right state ---- */
        vmovsd    (%rdi), %xmm1         /* rhoR */
        vmovsd   8(%rdi), %xmm2         /* uR */
        vmovsd  16(%rdi), %xmm3         /* vR */
        vmovsd  24(%rdi), %xmm4         /* wR */
        vmovsd  32(%rdi), %xmm5         /* pR */
        vmovsd  40(%rdi), %xmm6         /* gammaR */
        vmovsd  48(%rdi), %xmm7         /* epsR */

        vmovsd  -16(%rbp), %xmm0
        vcmpltsd %xmm0, %xmm1, %xmm8
        vcmpltsd %xmm0, %xmm5, %xmm9
        vorpd   %xmm9, %xmm8, %xmm8
        vmovmskpd %xmm8, %eax
        test    $1, %eax
        jne     .Lzero_flux

        vmovsd  %xmm1, -80(%rbp)        /* rhoR */
        vmovsd  %xmm2, -88(%rbp)        /* uR */
        vmovsd  %xmm3, -96(%rbp)        /* vR */
        vmovsd  %xmm4, -104(%rbp)       /* wR */
        vmovsd  %xmm5, -112(%rbp)       /* pR */

        vmulsd  %xmm5, %xmm6, %xmm8
        vdivsd  %xmm1, %xmm8, %xmm8
        vsqrtsd %xmm8, %xmm8, %xmm8
        vmovsd  %xmm8, -120(%rbp)       /* cR */

        vmulsd  %xmm2, %xmm2, %xmm9
        vmulsd  %xmm3, %xmm3, %xmm10
        vaddsd  %xmm10, %xmm9, %xmm9
        vmulsd  %xmm4, %xmm4, %xmm10
        vaddsd  %xmm10, %xmm9, %xmm9
        vmulsd  %xmm1, %xmm9, %xmm9
        vmulsd  .Lhalf(%rip), %xmm9, %xmm9
        vaddsd  %xmm7, %xmm9, %xmm9
        vmovsd  %xmm9, -128(%rbp)       /* ER */

        /* ---- wave speeds ----
         * SL = min(uL-cL, uR-cR), SR = max(uL+cL, uR+cR)
         */
        vmovsd  -32(%rbp), %xmm2        /* uL */
        vmovsd  -64(%rbp), %xmm3        /* cL */
        vmovsd  -88(%rbp), %xmm4        /* uR */
        vmovsd  -120(%rbp), %xmm5       /* cR */

        vsubsd  %xmm3, %xmm2, %xmm8     /* uL-cL */
        vsubsd  %xmm5, %xmm4, %xmm9     /* uR-cR */
        vminsd  %xmm9, %xmm8, %xmm8     /* SL */
        vmovsd  %xmm8, -136(%rbp)

        vaddsd  %xmm3, %xmm2, %xmm10    /* uL+cL */
        vaddsd  %xmm5, %xmm4, %xmm11    /* uR+cR */
        vmaxsd  %xmm11, %xmm10, %xmm10  /* SR */
        vmovsd  %xmm10, -144(%rbp)

        /* NL = SL - uL , NR = SR - uR */
        vsubsd  %xmm2, %xmm8, %xmm12    /* NL */
        vmovsd  %xmm12, -152(%rbp)
        vsubsd  %xmm4, %xmm10, %xmm13   /* NR */
        vmovsd  %xmm13, -160(%rbp)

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
        vmovsd  -24(%rbp), %xmm0        /* rhoL */
        vmulsd  %xmm12, %xmm0, %xmm14   /* rhoL*NL */
        vmovsd  -80(%rbp), %xmm1        /* rhoR */
        vmulsd  %xmm13, %xmm1, %xmm15   /* rhoR*NR */

        /* qstar = (rr*uR - rl*uL + pL - pR) / (rr - rl) */
        vmulsd  -88(%rbp), %xmm15, %xmm2   /* rr*uR */
        vmulsd  -32(%rbp), %xmm14, %xmm3   /* rl*uL */
        vsubsd  %xmm3, %xmm2, %xmm2
        vaddsd  -56(%rbp), %xmm2, %xmm2
        vsubsd  -112(%rbp), %xmm2, %xmm2
        vsubsd  %xmm14, %xmm15, %xmm3      /* rr - rl */
        vdivsd  %xmm3, %xmm2, %xmm2        /* qstar */
        vmovsd  %xmm2, -168(%rbp)

        /* pstar = rl*(qstar - uL) + pL */
        vsubsd  -32(%rbp), %xmm2, %xmm4
        vmulsd  %xmm14, %xmm4, %xmm4
        vaddsd  -56(%rbp), %xmm4, %xmm4
        vmovsd  %xmm4, -176(%rbp)          /* pstar */

        /* branch on SL, qstar, SR */
        vxorpd  %xmm7, %xmm7, %xmm7
        vmovsd  -136(%rbp), %xmm8          /* SL */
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
        vmovsd  -144(%rbp), %xmm9          /* SR */
        vcmpltsd %xmm7, %xmm9, %xmm5       /* SR < 0 */
        vmovmskpd %xmm5, %eax
        test    $1, %eax
        jne     .Lflux_FR
        jmp     .Lhllc_star_right

/* ---- F_L ---- */
.Lflux_FL:
        vmovsd  -24(%rbp), %xmm1        /* rho */
        vmovsd  -32(%rbp), %xmm2        /* u */
        vmovsd  -40(%rbp), %xmm3        /* v */
        vmovsd  -48(%rbp), %xmm4        /* w */
        vmovsd  -56(%rbp), %xmm5        /* p */
        vmovsd  -72(%rbp), %xmm6        /* E */
        jmp     .Lemit_F

/* ---- F_R ---- */
.Lflux_FR:
        vmovsd  -80(%rbp), %xmm1
        vmovsd  -88(%rbp), %xmm2
        vmovsd  -96(%rbp), %xmm3
        vmovsd  -104(%rbp), %xmm4
        vmovsd  -112(%rbp), %xmm5
        vmovsd  -128(%rbp), %xmm6
        jmp     .Lemit_F

/* emit F(state in xmm1..xmm6) to (%rcx) */
.Lemit_F:
        vmulsd  %xmm2, %xmm1, %xmm8     /* rho*u  = mass flux */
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
        vmovsd  -24(%rbp), %xmm1        /* rho */
        vmovsd  -32(%rbp), %xmm2        /* u */
        vmovsd  -40(%rbp), %xmm3        /* v */
        vmovsd  -48(%rbp), %xmm4        /* w */
        vmovsd  -56(%rbp), %xmm5        /* p */
        vmovsd  -72(%rbp), %xmm6        /* E */
        vmovsd  -136(%rbp), %xmm7       /* S = SL */
        vmovsd  -152(%rbp), %xmm0       /* N = NL */
        jmp     .Lemit_star

/* ---- F_R + SR*(U*_R - U_R) ---- */
.Lhllc_star_right:
        vmovsd  -80(%rbp), %xmm1
        vmovsd  -88(%rbp), %xmm2
        vmovsd  -96(%rbp), %xmm3
        vmovsd  -104(%rbp), %xmm4
        vmovsd  -112(%rbp), %xmm5
        vmovsd  -128(%rbp), %xmm6
        vmovsd  -144(%rbp), %xmm7       /* S = SR */
        vmovsd  -160(%rbp), %xmm0       /* N = NR */
        /* fallthrough */

/*
 * state : rho=xmm1 u=xmm2 v=xmm3 w=xmm4 p=xmm5 E=xmm6
 * S = xmm7, N = xmm0, qstar at -168, pstar at -176
 *
 * D   = S - qstar
 * k   = rho*N/D
 * U*  = (k, k*qstar, v*k, w*k, (E*N + pstar*qstar - p*u)/D)
 * U   = (rho, rho*u, rho*v, rho*w, E)
 * out = F + S*(U* - U)
 */
.Lemit_star:
        vmovsd  -168(%rbp), %xmm10      /* qstar */
        vsubsd  %xmm10, %xmm7, %xmm11   /* D = S - qstar */

        vmulsd  %xmm0, %xmm1, %xmm12    /* rho*N */
        vdivsd  %xmm11, %xmm12, %xmm12  /* k = rho*N/D */

        vmulsd  %xmm2, %xmm1, %xmm13    /* rho*u : mass flux / momentum U */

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
        vmovsd  -176(%rbp), %xmm15       /* pstar */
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
        vmovsd  -136(%rbp), %xmm8       /* SL */
        vcmpltsd %xmm8, %xmm7, %xmm5    /* 0 < SL  i.e. SL > 0 */
        vmovmskpd %xmm5, %eax
        test    $1, %eax
        jne     .Lflux_FL

        vmovsd  -144(%rbp), %xmm9       /* SR */
        vcmpltsd %xmm7, %xmm9, %xmm5    /* SR < 0 */
        vmovmskpd %xmm5, %eax
        test    $1, %eax
        jne     .Lflux_FR

        /* (SR*FL - SL*FR + SR*SL*(UR - UL)) / (SR - SL) */
        vsubsd  %xmm8, %xmm9, %xmm6     /* SR - SL */
        vmulsd  %xmm9, %xmm8, %xmm10    /* SR*SL */
        /* xmm8 = SL, xmm9 = SR, xmm10 = SR*SL, xmm6 = SR-SL */

        /* --- component 0: FL=rhoL*uL, FR=rhoR*uR, U=rho --- */
        vmovsd  -24(%rbp), %xmm1        /* rhoL */
        vmovsd  -32(%rbp), %xmm2        /* uL */
        vmovsd  -80(%rbp), %xmm3        /* rhoR */
        vmovsd  -88(%rbp), %xmm4        /* uR */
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
        vaddsd  -56(%rbp), %xmm0, %xmm0
        vmulsd  %xmm4, %xmm12, %xmm5    /* FR = mR*uR */
        vaddsd  -112(%rbp), %xmm5, %xmm5
        vmulsd  %xmm9, %xmm0, %xmm13
        vmulsd  %xmm8, %xmm5, %xmm14
        vsubsd  %xmm14, %xmm13, %xmm13
        vsubsd  %xmm11, %xmm12, %xmm15  /* mR - mL */
        vmulsd  %xmm10, %xmm15, %xmm15
        vaddsd  %xmm15, %xmm13, %xmm13
        vdivsd  %xmm6, %xmm13, %xmm13
        vmovsd  %xmm13, 8(%rcx)

        /* --- component 2: F = rho*u*v, U = rho*v --- */
        vmovsd  -40(%rbp), %xmm0        /* vL */
        vmovsd  -96(%rbp), %xmm5        /* vR */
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
        vmovsd  -48(%rbp), %xmm0        /* wL */
        vmovsd  -104(%rbp), %xmm5       /* wR */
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
        vmovsd  -72(%rbp), %xmm0        /* EL */
        vmovsd  -128(%rbp), %xmm5       /* ER */
        vaddsd  -56(%rbp), %xmm0, %xmm13
        vmulsd  %xmm2, %xmm13, %xmm13   /* FL */
        vaddsd  -112(%rbp), %xmm5, %xmm14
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

        add     $200, %rsp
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
