/*  spark_riemann -- 1-D hydrodynamic Riemann flux (HLLC / HLLE)
 *
 *  void spark_riemann(long n, const double *qm, const double *qp,
 *                     const long *shock, long hybrid,
 *                     double tiny, double *flux);
 */

        .text
        .globl  spark_riemann
        .type   spark_riemann, @function
spark_riemann:
        /* System V argument registers:
             %rdi  n                %rsi  qm
             %rdx  qp               %rcx  shock
             %r8   hybrid           %xmm0 tiny
             %r9   flux
         *
         *  local stack workspace (no callee-saved registers are touched):
         *      0    U_L[5]          40   U_R[5]
         *      80   F_L[5]          120  F_R[5]
         *      200  SL              208  SR
         *      216  0.5             224  qs
         *      232  ps
         */

        subq    $256, %rsp
        movsd   %xmm0, %xmm15              /* xmm15 = tiny (kept) */
        movq    %rdi, %r10                 /* r10 = n */
        xorl    %edi, %edi                 /* rdi = f = 0 */
        movq    %rdx, %r11                 /* r11 = &qp[7*f]     = state L of face f */
        leaq    56(%rsi), %rax             /* rax = &qm[7*(f+1)] = state R of face f */
        movq    %r9, %rsi                  /* rsi = running output pointer */
        movabsq $0x3fe0000000000000, %rdx  /* 0.5 */
        movq    %rdx, 216(%rsp)

        /* rcx = &shock[f] : shock[f] = cell f-1, shock[f+1] = cell f */

/* ============================ face loop ============================ */
.Lface:
        /* ---- tiny check: 0 < x < tiny  on rho_L, rho_R, p_L, p_R ---- */
        pxor    %xmm0, %xmm0

        movsd   (%r11), %xmm1              /* rho_L */
        ucomisd %xmm0, %xmm1
        jbe     .Lok1
        ucomisd %xmm15, %xmm1
        jb      .Lzero
.Lok1:
        movsd   (%rax), %xmm1              /* rho_R */
        ucomisd %xmm0, %xmm1
        jbe     .Lok2
        ucomisd %xmm15, %xmm1
        jb      .Lzero
.Lok2:
        movsd   32(%r11), %xmm1            /* p_L */
        ucomisd %xmm0, %xmm1
        jbe     .Lok3
        ucomisd %xmm15, %xmm1
        jb      .Lzero
.Lok3:
        movsd   32(%rax), %xmm1            /* p_R */
        ucomisd %xmm0, %xmm1
        jbe     .Lok4
        ucomisd %xmm15, %xmm1
        jb      .Lzero
.Lok4:

        /* ---------------- U_L , F_L from the qp block ---------------- */
        movsd   (%r11), %xmm0              /* rho */
        movsd   8(%r11), %xmm1             /* u */
        movsd   16(%r11), %xmm2            /* v */
        movsd   24(%r11), %xmm3            /* w */
        movsd   32(%r11), %xmm4            /* p */
        movsd   48(%r11), %xmm6            /* re */

        movapd  %xmm1, %xmm7
        mulsd   %xmm1, %xmm7               /* u^2 */
        movapd  %xmm2, %xmm8
        mulsd   %xmm2, %xmm8               /* v^2 */
        addsd   %xmm8, %xmm7
        movapd  %xmm3, %xmm8
        mulsd   %xmm3, %xmm8               /* w^2 */
        addsd   %xmm8, %xmm7               /* u^2+v^2+w^2 */
        mulsd   %xmm0, %xmm7
        mulsd   216(%rsp), %xmm7           /* 0.5*rho*(...) */
        addsd   %xmm6, %xmm7               /* E */

        movsd   %xmm0, (%rsp)              /* U_L[0] */
        mulsd   %xmm0, %xmm1               /* rho*u */
        movsd   %xmm1, 8(%rsp)             /* U_L[1] */
        movsd   %xmm1, 80(%rsp)            /* F_L[0] */
        movapd  %xmm2, %xmm8
        mulsd   %xmm0, %xmm8
        movsd   %xmm8, 16(%rsp)            /* U_L[2] */
        movapd  %xmm3, %xmm8
        mulsd   %xmm0, %xmm8
        movsd   %xmm8, 24(%rsp)            /* U_L[3] */
        movsd   %xmm7, 32(%rsp)            /* U_L[4] = E */

        movapd  %xmm1, %xmm8
        mulsd   8(%r11), %xmm8             /* rho*u*u */
        addsd   %xmm4, %xmm8               /* + p */
        movsd   %xmm8, 88(%rsp)            /* F_L[1] */
        movapd  %xmm1, %xmm8
        mulsd   16(%r11), %xmm8
        movsd   %xmm8, 96(%rsp)            /* F_L[2] */
        movapd  %xmm1, %xmm8
        mulsd   24(%r11), %xmm8
        movsd   %xmm8, 104(%rsp)           /* F_L[3] */
        movapd  %xmm7, %xmm8
        addsd   %xmm4, %xmm8               /* E+p */
        mulsd   8(%r11), %xmm8             /* *(u) */
        movsd   %xmm8, 112(%rsp)           /* F_L[4] */

        /* ---------------- U_R , F_R from the qm block ---------------- */
        movsd   (%rax), %xmm0              /* rho */
        movsd   8(%rax), %xmm1             /* u */
        movsd   16(%rax), %xmm2            /* v */
        movsd   24(%rax), %xmm3            /* w */
        movsd   32(%rax), %xmm4            /* p */
        movsd   48(%rax), %xmm6            /* re */

        movapd  %xmm1, %xmm7
        mulsd   %xmm1, %xmm7
        movapd  %xmm2, %xmm8
        mulsd   %xmm2, %xmm8
        addsd   %xmm8, %xmm7
        movapd  %xmm3, %xmm8
        mulsd   %xmm3, %xmm8
        addsd   %xmm8, %xmm7
        mulsd   %xmm0, %xmm7
        mulsd   216(%rsp), %xmm7
        addsd   %xmm6, %xmm7               /* E */

        movsd   %xmm0, 40(%rsp)            /* U_R[0] */
        mulsd   %xmm0, %xmm1               /* rho*u */
        movsd   %xmm1, 48(%rsp)            /* U_R[1] */
        movsd   %xmm1, 120(%rsp)           /* F_R[0] */
        movapd  %xmm2, %xmm8
        mulsd   %xmm0, %xmm8
        movsd   %xmm8, 56(%rsp)            /* U_R[2] */
        movapd  %xmm3, %xmm8
        mulsd   %xmm0, %xmm8
        movsd   %xmm8, 64(%rsp)            /* U_R[3] */
        movsd   %xmm7, 72(%rsp)            /* U_R[4] = E */

        movapd  %xmm1, %xmm8
        mulsd   8(%rax), %xmm8
        addsd   %xmm4, %xmm8
        movsd   %xmm8, 128(%rsp)           /* F_R[1] */
        movapd  %xmm1, %xmm8
        mulsd   16(%rax), %xmm8
        movsd   %xmm8, 136(%rsp)           /* F_R[2] */
        movapd  %xmm1, %xmm8
        mulsd   24(%rax), %xmm8
        movsd   %xmm8, 144(%rsp)           /* F_R[3] */
        movapd  %xmm7, %xmm8
        addsd   %xmm4, %xmm8
        mulsd   8(%rax), %xmm8
        movsd   %xmm8, 152(%rsp)           /* F_R[4] */

        /* ---------------------- SL , SR ---------------------- */
        movsd   40(%r11), %xmm0            /* gamma_L */
        mulsd   32(%r11), %xmm0            /* gamma_L*p_L */
        divsd   (%r11), %xmm0              /* /rho_L */
        sqrtsd  %xmm0, %xmm0               /* c_L */
        movsd   8(%r11), %xmm1             /* u_L */
        movapd  %xmm1, %xmm2
        subsd   %xmm0, %xmm1               /* u_L - c_L */
        addsd   %xmm0, %xmm2               /* u_L + c_L */

        movsd   40(%rax), %xmm3            /* gamma_R */
        mulsd   32(%rax), %xmm3
        divsd   (%rax), %xmm3
        sqrtsd  %xmm3, %xmm3               /* c_R */
        movsd   8(%rax), %xmm4             /* u_R */
        movapd  %xmm4, %xmm5
        subsd   %xmm3, %xmm4               /* u_R - c_R */
        addsd   %xmm3, %xmm5               /* u_R + c_R */

        minsd   %xmm4, %xmm1               /* SL */
        maxsd   %xmm5, %xmm2               /* SR */
        movsd   %xmm1, 200(%rsp)
        movsd   %xmm2, 208(%rsp)

        /* ---------------- which solver ? ---------------- */
        testq   %r8, %r8
        jz      .Lhllc
        movq    (%rcx), %rdx               /* shock of cell f-1 */
        orq     8(%rcx), %rdx              /* shock of cell f   */
        jnz     .Lhlle

/* ========================== HLLC solver ========================== */
.Lhllc:
        pxor    %xmm0, %xmm0
        movsd   200(%rsp), %xmm1           /* SL */
        ucomisd %xmm0, %xmm1
        jae     .LcopyFL                   /* SL >= 0  ->  F = F_L */

        /*  tL = SL - u_L , tR = SR - u_R  */
        movsd   208(%rsp), %xmm0           /* SR */
        subsd   8(%rax), %xmm0             /* tR */
        movsd   200(%rsp), %xmm1           /* SL */
        subsd   8(%r11), %xmm1             /* tL */

        /*  A = rho_R*tR , B = rho_L*tL  */
        movsd   (%rax), %xmm2
        mulsd   %xmm0, %xmm2               /* A */
        movsd   (%r11), %xmm3
        mulsd   %xmm1, %xmm3               /* B */

        /*  qs = ((rho_R*u_R)*tR - (rho_L*u_L)*tL + p_L - p_R) / (A - B)  */
        movsd   (%rax), %xmm4
        mulsd   8(%rax), %xmm4
        mulsd   %xmm0, %xmm4
        movsd   (%r11), %xmm5
        mulsd   8(%r11), %xmm5
        mulsd   %xmm1, %xmm5
        subsd   %xmm5, %xmm4
        addsd   32(%r11), %xmm4
        subsd   32(%rax), %xmm4
        movapd  %xmm2, %xmm5
        subsd   %xmm3, %xmm5               /* den */
        divsd   %xmm5, %xmm4               /* qs */
        movsd   %xmm4, 224(%rsp)

        /*  ps = B*(qs - u_L) + p_L  */
        movapd  %xmm4, %xmm5
        subsd   8(%r11), %xmm5             /* qs - u_L */
        mulsd   %xmm3, %xmm5
        addsd   32(%r11), %xmm5            /* ps */
        movsd   %xmm5, 232(%rsp)

        /*  pick the side K and the speed S  */
        pxor    %xmm0, %xmm0
        ucomisd %xmm0, %xmm4               /* qs ? 0 */
        jae     .LhllcL
        movsd   208(%rsp), %xmm1           /* SR */
        ucomisd %xmm0, %xmm1
        jae     .LhllcR
        jmp     .LcopyFR                   /* qs < 0 and SR < 0 -> F = F_R */

.LhllcL:
        movq    %r11, %rdx                 /* K = L */
        leaq    (%rsp), %r9                /* &U_K */
        movsd   200(%rsp), %xmm0           /* S = SL */
        jmp     .Lhllcbody
.LhllcR:
        movq    %rax, %rdx                 /* K = R */
        leaq    40(%rsp), %r9              /* &U_K */
        movsd   208(%rsp), %xmm0           /* S = SR */

.Lhllcbody:
        movsd   %xmm0, %xmm1
        subsd   224(%rsp), %xmm1           /* d = S - qs */
        movsd   %xmm0, %xmm2
        subsd   8(%rdx), %xmm2             /* S - u_K */

        movsd   (%rdx), %xmm3
        mulsd   %xmm2, %xmm3
        divsd   %xmm1, %xmm3               /* Us[0] = rho_K*(S-u_K)/d */

        movapd  %xmm3, %xmm4
        mulsd   224(%rsp), %xmm4           /* Us[1] = Us[0]*qs */

        movsd   (%rdx), %xmm5
        mulsd   16(%rdx), %xmm5
        mulsd   %xmm2, %xmm5
        divsd   %xmm1, %xmm5               /* Us[2] */

        movsd   (%rdx), %xmm6
        mulsd   24(%rdx), %xmm6
        mulsd   %xmm2, %xmm6
        divsd   %xmm1, %xmm6               /* Us[3] */

        movsd   32(%r9), %xmm7             /* E_K */
        mulsd   %xmm2, %xmm7
        divsd   %xmm1, %xmm7
        movsd   232(%rsp), %xmm8           /* ps */
        mulsd   224(%rsp), %xmm8           /* ps*qs */
        movsd   32(%rdx), %xmm9            /* p_K */
        mulsd   8(%rdx), %xmm9             /* p_K*u_K */
        subsd   %xmm9, %xmm8
        divsd   %xmm1, %xmm8
        addsd   %xmm8, %xmm7               /* Us[4] */

        /*  F[i] = F_K[i] + S*(Us[i] - U_K[i])  */
        movapd  %xmm3, %xmm10
        subsd   (%r9), %xmm10
        mulsd   %xmm0, %xmm10
        addsd   80(%r9), %xmm10
        movsd   %xmm10, (%rsi)

        movapd  %xmm4, %xmm10
        subsd   8(%r9), %xmm10
        mulsd   %xmm0, %xmm10
        addsd   88(%r9), %xmm10
        movsd   %xmm10, 8(%rsi)

        movapd  %xmm5, %xmm10
        subsd   16(%r9), %xmm10
        mulsd   %xmm0, %xmm10
        addsd   96(%r9), %xmm10
        movsd   %xmm10, 16(%rsi)

        movapd  %xmm6, %xmm10
        subsd   24(%r9), %xmm10
        mulsd   %xmm0, %xmm10
        addsd   104(%r9), %xmm10
        movsd   %xmm10, 24(%rsi)

        movapd  %xmm7, %xmm10
        subsd   32(%r9), %xmm10
        mulsd   %xmm0, %xmm10
        addsd   112(%r9), %xmm10
        movsd   %xmm10, 32(%rsi)

        jmp     .Lnext

/* ========================== HLLE solver ========================== */
.Lhlle:
        pxor    %xmm0, %xmm0
        movsd   200(%rsp), %xmm1           /* SL */
        ucomisd %xmm0, %xmm1
        ja      .LcopyFL                   /* SL > 0  ->  F = F_L */
        movsd   208(%rsp), %xmm2           /* SR */
        ucomisd %xmm0, %xmm2
        jb      .LcopyFR                   /* SR < 0  ->  F = F_R */

        movsd   %xmm2, %xmm3
        subsd   %xmm1, %xmm3               /* den = SR - SL */
        movapd  %xmm2, %xmm4
        mulsd   %xmm1, %xmm4               /* SR*SL */

        /*  F[i] = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)  */
        movsd   80(%rsp), %xmm5
        mulsd   %xmm2, %xmm5               /* SR*F_L[i] */
        movsd   120(%rsp), %xmm6
        mulsd   %xmm1, %xmm6               /* SL*F_R[i] */
        subsd   %xmm6, %xmm5
        movsd   40(%rsp), %xmm6
        subsd   (%rsp), %xmm6              /* U_R[i]-U_L[i] */
        mulsd   %xmm4, %xmm6
        addsd   %xmm6, %xmm5
        divsd   %xmm3, %xmm5
        movsd   %xmm5, (%rsi)

        movsd   88(%rsp), %xmm5
        mulsd   %xmm2, %xmm5
        movsd   128(%rsp), %xmm6
        mulsd   %xmm1, %xmm6
        subsd   %xmm6, %xmm5
        movsd   48(%rsp), %xmm6
        subsd   8(%rsp), %xmm6
        mulsd   %xmm4, %xmm6
        addsd   %xmm6, %xmm5
        divsd   %xmm3, %xmm5
        movsd   %xmm5, 8(%rsi)

        movsd   96(%rsp), %xmm5
        mulsd   %xmm2, %xmm5
        movsd   136(%rsp), %xmm6
        mulsd   %xmm1, %xmm6
        subsd   %xmm6, %xmm5
        movsd   56(%rsp), %xmm6
        subsd   16(%rsp), %xmm6
        mulsd   %xmm4, %xmm6
        addsd   %xmm6, %xmm5
        divsd   %xmm3, %xmm5
        movsd   %xmm5, 16(%rsi)

        movsd   104(%rsp), %xmm5
        mulsd   %xmm2, %xmm5
        movsd   144(%rsp), %xmm6
        mulsd   %xmm1, %xmm6
        subsd   %xmm6, %xmm5
        movsd   64(%rsp), %xmm6
        subsd   24(%rsp), %xmm6
        mulsd   %xmm4, %xmm6
        addsd   %xmm6, %xmm5
        divsd   %xmm3, %xmm5
        movsd   %xmm5, 24(%rsi)

        movsd   112(%rsp), %xmm5
        mulsd   %xmm2, %xmm5
        movsd   152(%rsp), %xmm6
        mulsd   %xmm1, %xmm6
        subsd   %xmm6, %xmm5
        movsd   72(%rsp), %xmm6
        subsd   32(%rsp), %xmm6
        mulsd   %xmm4, %xmm6
        addsd   %xmm6, %xmm5
        divsd   %xmm3, %xmm5
        movsd   %xmm5, 32(%rsi)

        jmp     .Lnext

/* ======================= trivial flux copies ====================== */
.LcopyFL:
        leaq    80(%rsp), %rdx
        jmp     .Lcopy5
.LcopyFR:
        leaq    120(%rsp), %rdx
.Lcopy5:
        movsd   (%rdx), %xmm0
        movsd   %xmm0, (%rsi)
        movsd   8(%rdx), %xmm0
        movsd   %xmm0, 8(%rsi)
        movsd   16(%rdx), %xmm0
        movsd   %xmm0, 16(%rsi)
        movsd   24(%rdx), %xmm0
        movsd   %xmm0, 24(%rsi)
        movsd   32(%rdx), %xmm0
        movsd   %xmm0, 32(%rsi)
        jmp     .Lnext

.Lzero:
        xorl    %edx, %edx
        movq    %rdx, (%rsi)
        movq    %rdx, 8(%rsi)
        movq    %rdx, 16(%rsi)
        movq    %rdx, 24(%rsi)
        movq    %rdx, 32(%rsi)

/* ========================= next face / return ===================== */
.Lnext:
        addq    $56, %r11                  /* next L block  */
        addq    $56, %rax                  /* next R block  */
        addq    $8, %rcx                   /* next shock[i] */
        addq    $40, %rsi                  /* next flux     */
        addq    $1, %rdi                   /* f := f + 1    */
        cmpq    %r10, %rdi                 /* f - n         */
        jle     .Lface

        addq    $256, %rsp
        ret

        .size   spark_riemann, .-spark_riemann

        .section .note.GNU-stack,"",@progbits
