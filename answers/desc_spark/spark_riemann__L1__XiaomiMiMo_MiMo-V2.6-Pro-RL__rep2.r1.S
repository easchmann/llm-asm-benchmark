/*
 *  void spark_riemann(long n, const double *qm, const double *qp,
 *                     const long *shock, long hybrid, double tiny,
 *                     double *flux)
 *
 *  HLLC / HLLE flux solver for the 5-component Euler state
 *  (mass, x-, y-, z-momentum, energy).
 *
 *  System V AMD64:  rdi = n, rsi = qm, rdx = qp, rcx = shock,
 *                   r8  = hybrid, xmm0 = tiny, r9 = flux.
 *
 *  Face f (0 .. n):
 *     L = qp of cell f-1 = qp + 7*f      (state left of the face)
 *     R = qm of cell f   = qm + 7*(f+1)  (state right of the face)
 *
 *  Scratch frame (regular stack, no calls are made):
 *     0    : SL            8   : SR
 *    16    : qs           24   : ps
 *    32    : U_L[5] , 72  : F_L[5]      (side block base = rsp+32)
 *   112    : U_R[5] , 152 : F_R[5]      (side block base = rsp+112)
 *   192    : scratch (c's, Us[5], S, sR/sL, denom, d)
 */

        .section        .rodata
        .p2align 3
.Lhalf:
        .double 0.5

        .text
        .p2align 4
        .globl  spark_riemann
        .type   spark_riemann, @function
spark_riemann:
        subq    $256, %rsp
        movsd   %xmm0, %xmm15           /* xmm15 = tiny  (kept whole loop) */
        xorpd   %xmm0, %xmm0            /* xmm0  = 0.0                      */

        addq    $56, %rsi               /* R0 = qm + 7*(0+1) = qm + 56      */
        /* rdx = qp + 7*0 = L0                                          */
        leaq    1(%rdi), %r11           /* number of faces = n + 1          */

        .p2align 4
.Lface:
        /* ---- L = qp of cell f-1  (base %rdx) ---- */
        movsd   0(%rdx),  %xmm1         /* rho_L */
        movsd   8(%rdx),  %xmm2         /* u_L   */
        movsd   16(%rdx), %xmm3         /* v_L   */
        movsd   24(%rdx), %xmm4         /* w_L   */
        movsd   32(%rdx), %xmm5         /* p_L   */
        movsd   40(%rdx), %xmm6         /* gam_L */
        movsd   48(%rdx), %xmm7         /* re_L  */

        /* ---- R = qm of cell f    (base %rsi) ---- */
        movsd   0(%rsi),  %xmm8         /* rho_R */
        movsd   8(%rsi),  %xmm9         /* u_R   */
        movsd   16(%rsi), %xmm10        /* v_R   */
        movsd   24(%rsi), %xmm11        /* w_R   */
        movsd   32(%rsi), %xmm12        /* p_R   */
        movsd   40(%rsi), %xmm13        /* gam_R */
        movsd   48(%rsi), %xmm14        /* re_R  */

        /* ---- 0 < rho/p < tiny  =>  zero flux, next face ---- */
        comisd  %xmm0, %xmm1            /* rho_L ? 0    */
        jbe     .Lg2
        comisd  %xmm15, %xmm1           /* rho_L ? tiny */
        jb      .Lzero
.Lg2:
        comisd  %xmm0, %xmm8            /* rho_R ? 0    */
        jbe     .Lg3
        comisd  %xmm15, %xmm8           /* rho_R ? tiny */
        jb      .Lzero
.Lg3:
        comisd  %xmm0, %xmm5            /* p_L ? 0      */
        jbe     .Lg4
        comisd  %xmm15, %xmm5           /* p_L ? tiny   */
        jb      .Lzero
.Lg4:
        comisd  %xmm0, %xmm12           /* p_R ? 0      */
        jbe     .Lg5
        comisd  %xmm15, %xmm12          /* p_R ? tiny   */
        jb      .Lzero
.Lg5:
        /* ---- sound speeds ---- */
        mulsd   %xmm5, %xmm6            /* gam_L * p_L   */
        divsd   %xmm1, %xmm6            /* / rho_L       */
        sqrtsd  %xmm6, %xmm6            /* c_L           */
        mulsd   %xmm12, %xmm13          /* gam_R * p_R   */
        divsd   %xmm8, %xmm13           /* / rho_R       */
        sqrtsd  %xmm13, %xmm13          /* c_R           */

        /* ---- SL = min(u_L-c_L, u_R-c_R), SR = max(u_L+c_L, u_R+c_R) ---- */
        movsd   %xmm6,  192(%rsp)       /* c_L */
        movsd   %xmm13, 200(%rsp)       /* c_R */
        movsd   %xmm2,  %xmm6           /* u_L */
        subsd   192(%rsp), %xmm6        /* u_L - c_L */
        movsd   %xmm9,  %xmm13          /* u_R */
        subsd   200(%rsp), %xmm13       /* u_R - c_R */
        minsd   %xmm13, %xmm6           /* SL */
        movsd   %xmm6,  0(%rsp)         /* SL */
        movsd   %xmm2,  %xmm6           /* u_L */
        addsd   192(%rsp), %xmm6        /* u_L + c_L */
        movsd   %xmm9,  %xmm13          /* u_R */
        addsd   200(%rsp), %xmm13       /* u_R + c_R */
        maxsd   %xmm13, %xmm6           /* SR */
        movsd   %xmm6,  8(%rsp)         /* SR */

        /* ---- U_L , F_L ---- */
        movapd  %xmm2, %xmm6
        mulsd   %xmm2, %xmm6            /* u_L^2 */
        movapd  %xmm3, %xmm13
        mulsd   %xmm3, %xmm13           /* v_L^2 */
        addsd   %xmm13, %xmm6
        movapd  %xmm4, %xmm13
        mulsd   %xmm4, %xmm13           /* w_L^2 */
        addsd   %xmm13, %xmm6           /* u^2+v^2+w^2          */
        movsd   .Lhalf(%rip), %xmm13
        mulsd   %xmm1, %xmm13           /* 0.5*rho_L            */
        mulsd   %xmm6, %xmm13           /* 0.5*rho_L*(u^2+)     */
        addsd   %xmm7, %xmm13           /* + re_L  = E_L        */
        movsd   %xmm13, 64(%rsp)        /* U_L[4]               */

        movapd  %xmm1, %xmm6            /* rho_L */
        mulsd   %xmm2, %xmm6            /* rho_L*u_L            */
        movsd   %xmm1,  32(%rsp)        /* U_L[0] = rho_L       */
        movsd   %xmm6,  40(%rsp)        /* U_L[1]               */
        movsd   %xmm6,  72(%rsp)        /* F_L[0] = rho_L*u_L   */
        movsd   %xmm1,  %xmm13
        mulsd   %xmm3, %xmm13
        movsd   %xmm13, 48(%rsp)        /* U_L[2] = rho_L*v_L   */
        movsd   %xmm1,  %xmm13
        mulsd   %xmm4, %xmm13
        movsd   %xmm13, 56(%rsp)        /* U_L[3] = rho_L*w_L   */
        movsd   %xmm6,  %xmm13
        mulsd   %xmm3, %xmm13
        movsd   %xmm13, 88(%rsp)        /* F_L[2]               */
        movsd   %xmm6,  %xmm13
        mulsd   %xmm4, %xmm13
        movsd   %xmm13, 96(%rsp)        /* F_L[3]               */
        movsd   %xmm6,  %xmm13
        mulsd   %xmm2, %xmm13
        addsd   %xmm5, %xmm13
        movsd   %xmm13, 80(%rsp)        /* F_L[1] = rho*u*u + p */
        movsd   64(%rsp), %xmm13        /* E_L                  */
        addsd   %xmm5, %xmm13           /* E_L + p_L            */
        mulsd   %xmm2, %xmm13           /* *(u_L)               */
        movsd   %xmm13, 104(%rsp)       /* F_L[4]               */

        /* ---- U_R , F_R ---- */
        movapd  %xmm9, %xmm6
        mulsd   %xmm9, %xmm6            /* u_R^2 */
        movapd  %xmm10, %xmm13
        mulsd   %xmm10, %xmm13          /* v_R^2 */
        addsd   %xmm13, %xmm6
        movapd  %xmm11, %xmm13
        mulsd   %xmm11, %xmm13          /* w_R^2 */
        addsd   %xmm13, %xmm6
        movsd   .Lhalf(%rip), %xmm13
        mulsd   %xmm8, %xmm13           /* 0.5*rho_R            */
        mulsd   %xmm6, %xmm13
        addsd   %xmm14, %xmm13          /* + re_R  = E_R        */
        movsd   %xmm13, 144(%rsp)       /* U_R[4]               */

        movapd  %xmm8, %xmm6            /* rho_R */
        mulsd   %xmm9, %xmm6            /* rho_R*u_R            */
        movsd   %xmm8,  112(%rsp)       /* U_R[0]               */
        movsd   %xmm6,  120(%rsp)       /* U_R[1]               */
        movsd   %xmm6,  152(%rsp)       /* F_R[0]               */
        movsd   %xmm8,  %xmm13
        mulsd   %xmm10, %xmm13
        movsd   %xmm13, 128(%rsp)       /* U_R[2]               */
        movsd   %xmm8,  %xmm13
        mulsd   %xmm11, %xmm13
        movsd   %xmm13, 136(%rsp)       /* U_R[3]               */
        movsd   %xmm6,  %xmm13
        mulsd   %xmm10, %xmm13
        movsd   %xmm13, 168(%rsp)       /* F_R[2]               */
        movsd   %xmm6,  %xmm13
        mulsd   %xmm11, %xmm13
        movsd   %xmm13, 176(%rsp)       /* F_R[3]               */
        movsd   %xmm6,  %xmm13
        mulsd   %xmm9, %xmm13
        addsd   %xmm12, %xmm13
        movsd   %xmm13, 160(%rsp)       /* F_R[1]               */
        movsd   144(%rsp), %xmm13       /* E_R                  */
        addsd   %xmm12, %xmm13
        mulsd   %xmm9, %xmm13
        movsd   %xmm13, 184(%rsp)       /* F_R[4]               */

        /* ---- HLLE (hybrid and shocked) or HLLC ---- */
        testq   %r8, %r8
        jz      .Lhllc
        cmpq    $0, (%rcx)              /* shock of cell f-1 = shock[f]   */
        jne     .Lhlle
        cmpq    $0, 8(%rcx)             /* shock of cell f   = shock[f+1] */
        jne     .Lhlle

        /* ============================================================
         *  HLLC
         * ============================================================ */
.Lhllc:
        movsd   0(%rsp), %xmm6          /* SL                   */
        comisd  %xmm0, %xmm6            /* SL ? 0               */
        jae     .LcopyFL                /* SL >= 0  -> F_L      */

        /* sR = SR-u_R , sL = SL-u_L */
        movsd   8(%rsp), %xmm6          /* SR                   */
        subsd   %xmm9, %xmm6            /* SR - u_R             */
        movsd   0(%rsp), %xmm13         /* SL                   */
        subsd   %xmm2, %xmm13           /* SL - u_L             */
        movsd   %xmm6,  240(%rsp)       /* sR                   */
        movsd   %xmm13, 248(%rsp)       /* sL                   */

        /* denom = rho_R*sR - rho_L*sL */
        movsd   %xmm6, %xmm3
        mulsd   %xmm8, %xmm3            /* rho_R * sR           */
        movsd   %xmm13, %xmm4
        mulsd   %xmm1, %xmm4            /* rho_L * sL           */
        subsd   %xmm4, %xmm3            /* denom                */
        movsd   %xmm3, 216(%rsp)        /* denom                */

        /* num = rho_R*u_R*sR - rho_L*u_L*sL + p_L - p_R */
        movsd   %xmm8, %xmm3            /* rho_R                */
        mulsd   %xmm9, %xmm3            /* rho_R*u_R            */
        mulsd   240(%rsp), %xmm3        /* * sR                 */
        movsd   %xmm1, %xmm4            /* rho_L                */
        mulsd   %xmm2, %xmm4            /* rho_L*u_L            */
        mulsd   248(%rsp), %xmm4        /* * sL                 */
        subsd   %xmm4, %xmm3            /* num part             */
        addsd   %xmm5, %xmm3            /* + p_L                */
        subsd   %xmm12, %xmm3           /* - p_R                */
        divsd   216(%rsp), %xmm3        /* qs                   */
        movsd   %xmm3, 16(%rsp)         /* qs                   */

        /* ps = rho_L*(SL-u_L)*(qs-u_L) + p_L */
        movsd   248(%rsp), %xmm4        /* sL                   */
        mulsd   %xmm1, %xmm4            /* rho_L*sL             */
        movsd   %xmm3, %xmm6            /* qs                   */
        subsd   %xmm2, %xmm6            /* qs - u_L             */
        mulsd   %xmm6, %xmm4            /* rho_L*sL*(qs-u_L)    */
        addsd   %xmm5, %xmm4            /* + p_L  = ps          */
        movsd   %xmm4, 24(%rsp)         /* ps                   */

        /* pick the starred state */
        comisd  %xmm0, %xmm3            /* qs ? 0               */
        jae     .LkL
        movsd   8(%rsp), %xmm6          /* SR                   */
        comisd  %xmm0, %xmm6            /* SR ? 0               */
        jae     .LkR
        jmp     .LcopyFR                /* F = F_R              */

.LkL:
        movq    %rdx, %rdi              /* K = L  (qp state)    */
        leaq    32(%rsp), %r10          /* block of U_L , F_L   */
        movsd   0(%rsp), %xmm6          /* S = SL               */
        movsd   %xmm6, 240(%rsp)
        jmp     .Lkgo
.LkR:
        movq    %rsi, %rdi              /* K = R  (qm state)    */
        leaq    112(%rsp), %r10         /* block of U_R , F_R   */
        movsd   8(%rsp), %xmm6          /* S = SR               */
        movsd   %xmm6, 240(%rsp)

        /*  Us = (rho*(S-u)/d , ...*qs , ...*v , ...*w ,
                 E*(S-u)/d + (ps*qs - p*u)/d )  ,  d = S - qs       */
.Lkgo:
        movsd   240(%rsp), %xmm6        /* S                    */
        movsd   8(%rdi), %xmm1          /* u_K                  */
        subsd   %xmm1, %xmm6            /* nu = S - u_K         */
        movsd   16(%rsp), %xmm2         /* qs                   */
        movsd   %xmm6, %xmm3            /* nu                   */
        subsd   %xmm2, %xmm3            /* d = S - qs           */
        movsd   %xmm3, 248(%rsp)        /* d                    */

        movsd   0(%rdi), %xmm1          /* rho_K                */
        mulsd   %xmm6, %xmm1            /* rho_K*nu             */
        divsd   %xmm3, %xmm1            /* / d   = Us0          */
        movsd   %xmm1, 192(%rsp)        /* Us[0]                */

        movsd   %xmm1, %xmm4
        mulsd   %xmm2, %xmm4            /* Us0*qs               */
        movsd   %xmm4, 200(%rsp)        /* Us[1]                */

        movsd   0(%rdi), %xmm4          /* rho_K                */
        mulsd   16(%rdi), %xmm4         /* rho_K*v_K            */
        mulsd   %xmm6, %xmm4            /* * nu                 */
        divsd   %xmm3, %xmm4            /* / d                  */
        movsd   %xmm4, 208(%rsp)        /* Us[2]                */

        movsd   0(%rdi), %xmm4          /* rho_K                */
        mulsd   24(%rdi), %xmm4         /* rho_K*w_K            */
        mulsd   %xmm6, %xmm4
        divsd   %xmm3, %xmm4
        movsd   %xmm4, 216(%rsp)        /* Us[3]                */

        movsd   32(%r10), %xmm4         /* E_K                  */
        mulsd   %xmm6, %xmm4            /* E_K*nu               */
        divsd   %xmm3, %xmm4            /* / d                  */
        movsd   24(%rsp), %xmm5         /* ps                   */
        mulsd   %xmm2, %xmm5            /* ps*qs                */
        movsd   32(%rdi), %xmm7         /* p_K                  */
        mulsd   8(%rdi), %xmm7          /* * u_K                */
        subsd   %xmm7, %xmm5            /* ps*qs - p_K*u_K      */
        divsd   %xmm3, %xmm5            /* / d                  */
        addsd   %xmm5, %xmm4
        movsd   %xmm4, 224(%rsp)        /* Us[4]                */

        /*  F = F_K + S*(Us - U_K)   ; U_K = 0(%r10), F_K = 40(%r10) */
        movsd   192(%rsp), %xmm6
        subsd   0(%r10), %xmm6
        mulsd   240(%rsp), %xmm6
        addsd   40(%r10), %xmm6
        movsd   %xmm6, 0(%r9)

        movsd   200(%rsp), %xmm6
        subsd   8(%r10), %xmm6
        mulsd   240(%rsp), %xmm6
        addsd   48(%r10), %xmm6
        movsd   %xmm6, 8(%r9)

        movsd   208(%rsp), %xmm6
        subsd   16(%r10), %xmm6
        mulsd   240(%rsp), %xmm6
        addsd   56(%r10), %xmm6
        movsd   %xmm6, 16(%r9)

        movsd   216(%rsp), %xmm6
        subsd   24(%r10), %xmm6
        mulsd   240(%rsp), %xmm6
        addsd   64(%r10), %xmm6
        movsd   %xmm6, 24(%r9)

        movsd   224(%rsp), %xmm6
        subsd   32(%r10), %xmm6
        mulsd   240(%rsp), %xmm6
        addsd   72(%r10), %xmm6
        movsd   %xmm6, 32(%r9)
        jmp     .Lnext

        /* ============================================================
         *  HLLE
         * ============================================================ */
.Lhlle:
        movsd   0(%rsp), %xmm1          /* SL                   */
        comisd  %xmm0, %xmm1            /* SL ? 0               */
        ja      .LcopyFL                /* SL > 0  -> F_L       */
        movsd   8(%rsp), %xmm2          /* SR                   */
        comisd  %xmm0, %xmm2            /* SR ? 0               */
        jb      .LcopyFR                /* SR < 0  -> F_R       */

        leaq    32(%rsp), %r10          /* U_L/F_L at 0/40,
                                           U_R/F_R at 80/120    */
        movapd  %xmm1, %xmm3
        mulsd   %xmm2, %xmm3            /* SL*SR                */
        movsd   %xmm2, %xmm4
        subsd   %xmm1, %xmm4            /* SR - SL              */

        /*  (SR*F_L - SL*F_R + SR*SL*(U_R-U_L)) / (SR-SL)            */
        movsd   120(%r10), %xmm5        /* F_R[0]               */
        mulsd   %xmm1, %xmm5            /* SL*F_R[0]            */
        movsd   40(%r10), %xmm6         /* F_L[0]               */
        mulsd   %xmm2, %xmm6            /* SR*F_L[0]            */
        subsd   %xmm5, %xmm6
        movsd   80(%r10), %xmm5         /* U_R[0]               */
        subsd   0(%r10), %xmm5          /* U_R[0]-U_L[0]        */
        mulsd   %xmm3, %xmm5
        addsd   %xmm5, %xmm6
        divsd   %xmm4, %xmm6
        movsd   %xmm6, 0(%r9)

        movsd   128(%r10), %xmm5        /* F_R[1]               */
        mulsd   %xmm1, %xmm5
        movsd   48(%r10), %xmm6         /* F_L[1]               */
        mulsd   %xmm2, %xmm6
        subsd   %xmm5, %xmm6
        movsd   88(%r10), %xmm5         /* U_R[1]               */
        subsd   8(%r10), %xmm5
        mulsd   %xmm3, %xmm5
        addsd   %xmm5, %xmm6
        divsd   %xmm4, %xmm6
        movsd   %xmm6, 8(%r9)

        movsd   136(%r10), %xmm5        /* F_R[2]               */
        mulsd   %xmm1, %xmm5
        movsd   56(%r10), %xmm6         /* F_L[2]               */
        mulsd   %xmm2, %xmm6
        subsd   %xmm5, %xmm6
        movsd   96(%r10), %xmm5         /* U_R[2]               */
        subsd   16(%r10), %xmm5
        mulsd   %xmm3, %xmm5
        addsd   %xmm5, %xmm6
        divsd   %xmm4, %xmm6
        movsd   %xmm6, 16(%r9)

        movsd   144(%r10), %xmm5        /* F_R[3]               */
        mulsd   %xmm1, %xmm5
        movsd   64(%r10), %xmm6         /* F_L[3]               */
        mulsd   %xmm2, %xmm6
        subsd   %xmm5, %xmm6
        movsd   104(%r10), %xmm5        /* U_R[3]               */
        subsd   24(%r10), %xmm5
        mulsd   %xmm3, %xmm5
        addsd   %xmm5, %xmm6
        divsd   %xmm4, %xmm6
        movsd   %xmm6, 24(%r9)

        movsd   152(%r10), %xmm5        /* F_R[4]               */
        mulsd   %xmm1, %xmm5
        movsd   72(%r10), %xmm6         /* F_L[4]               */
        mulsd   %xmm2, %xmm6
        subsd   %xmm5, %xmm6
        movsd   112(%r10), %xmm5        /* U_R[4]               */
        subsd   32(%r10), %xmm5
        mulsd   %xmm3, %xmm5
        addsd   %xmm5, %xmm6
        divsd   %xmm4, %xmm6
        movsd   %xmm6, 32(%r9)
        jmp     .Lnext

        /* ---- copy F_L ---- */
.LcopyFL:
        movsd   72(%rsp), %xmm6
        movsd   %xmm6, 0(%r9)
        movsd   80(%rsp), %xmm6
        movsd   %xmm6, 8(%r9)
        movsd   88(%rsp), %xmm6
        movsd   %xmm6, 16(%r9)
        movsd   96(%rsp), %xmm6
        movsd   %xmm6, 24(%r9)
        movsd   104(%rsp), %xmm6
        movsd   %xmm6, 32(%r9)
        jmp     .Lnext

        /* ---- copy F_R ---- */
.LcopyFR:
        movsd   152(%rsp), %xmm6
        movsd   %xmm6, 0(%r9)
        movsd   160(%rsp), %xmm6
        movsd   %xmm6, 8(%r9)
        movsd   168(%rsp), %xmm6
        movsd   %xmm6, 16(%r9)
        movsd   176(%rsp), %xmm6
        movsd   %xmm6, 24(%r9)
        movsd   184(%rsp), %xmm6
        movsd   %xmm6, 32(%r9)
        jmp     .Lnext

        /* ---- degenerate state: zero flux ---- */
.Lzero:
        movsd   %xmm0, 0(%r9)
        movsd   %xmm0, 8(%r9)
        movsd   %xmm0, 16(%r9)
        movsd   %xmm0, 24(%r9)
        movsd   %xmm0, 32(%r9)

        /* ---- next face ---- */
.Lnext:
        addq    $56, %rdx               /* next L state         */
        addq    $56, %rsi               /* next R state         */
        addq    $8,  %rcx               /* next shock cell      */
        addq    $40, %r9                /* next face flux       */
        decq    %r11
        jnz     .Lface

        addq    $256, %rsp
        ret
        .size   spark_riemann, .-spark_riemann

        .section        .note.GNU-stack,"",@progbits
