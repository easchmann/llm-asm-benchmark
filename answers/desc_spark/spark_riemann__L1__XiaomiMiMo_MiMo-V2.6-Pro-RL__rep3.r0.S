/*
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny,
 *                    double *flux);
 *
 * System V AMD64 ABI:
 *      rdi = n, rsi = qm, rdx = qp, rcx = shock,
 *      r8  = hybrid, xmm0 = tiny, r9 = flux
 *
 * Per-face data is kept in a local scratch area:
 *      0   .. 39   U_L[0..4]
 *      40  .. 79   F_L[0..4]
 *      80  .. 119  U_R[0..4]
 *      120 .. 159  F_R[0..4]
 *      160         SL
 *      168         SR
 *      176 .. 215  Us[0..4]   (temporaries of the HLLC branch)
 */

        .section        .rodata
        .align          8
.Lhalf:
        .double         0.5

        .text
        .globl          spark_riemann
        .type           spark_riemann, @function
spark_riemann:
        subq            $256, %rsp
        incq            %rdi                    /* rdi = n+1 = #faces */

/* ====================================================================== */
.Lface:
        /* ---- "tiny" guard: rho_L, p_L, rho_R, p_R in (0, tiny) ? ------- */
        xorl            %eax, %eax
        vxorpd          %xmm15, %xmm15, %xmm15

        vmovsd          (%rdx), %xmm1           /* rho_L */
        vcomisd         %xmm15, %xmm1
        seta            %r10b                   /* rho_L > 0 */
        vcomisd         %xmm0, %xmm1
        setb            %r11b                   /* rho_L < tiny */
        andb            %r10b, %r11b
        orb             %r11b, %al

        vmovsd          32(%rdx), %xmm1         /* p_L */
        vcomisd         %xmm15, %xmm1
        seta            %r10b
        vcomisd         %xmm0, %xmm1
        setb            %r11b
        andb            %r10b, %r11b
        orb             %r11b, %al

        vmovsd          (%rsi), %xmm1           /* rho_R */
        vcomisd         %xmm15, %xmm1
        seta            %r10b
        vcomisd         %xmm0, %xmm1
        setb            %r11b
        andb            %r10b, %r11b
        orb             %r11b, %al

        vmovsd          32(%rsi), %xmm1         /* p_R */
        vcomisd         %xmm15, %xmm1
        seta            %r10b
        vcomisd         %xmm0, %xmm1
        setb            %r11b
        andb            %r10b, %r11b
        orb             %r11b, %al

        testb           %al, %al
        jne             .Lzero

        /* ---- sound speeds and signal speeds --------------------------- */
        vmovsd          40(%rdx), %xmm1         /* gam_L */
        vmulsd          32(%rdx), %xmm1, %xmm1
        vdivsd          (%rdx), %xmm1, %xmm1
        vsqrtsd         %xmm1, %xmm1, %xmm1     /* cL */
        vmovsd          8(%rdx), %xmm2          /* u_L */
        vsubsd          %xmm1, %xmm2, %xmm3     /* u_L - cL */
        vaddsd          %xmm1, %xmm2, %xmm4     /* u_L + cL */

        vmovsd          40(%rsi), %xmm5         /* gam_R */
        vmulsd          32(%rsi), %xmm5, %xmm5
        vdivsd          (%rsi), %xmm5, %xmm5
        vsqrtsd         %xmm5, %xmm5, %xmm5     /* cR */
        vmovsd          8(%rsi), %xmm6          /* u_R */
        vsubsd          %xmm5, %xmm6, %xmm7     /* u_R - cR */
        vaddsd          %xmm5, %xmm6, %xmm8     /* u_R + cR */

        vminsd          %xmm7, %xmm3, %xmm9     /* SL */
        vmaxsd          %xmm8, %xmm4, %xmm10    /* SR */
        vmovsd          %xmm9, 160(%rsp)
        vmovsd          %xmm10, 168(%rsp)

        /* ---- U_L and F_L --------------------------------------------- */
        vmovsd          (%rdx), %xmm1           /* rho */
        vmovsd          8(%rdx), %xmm2          /* u    */
        vmovsd          16(%rdx), %xmm3         /* v    */
        vmovsd          24(%rdx), %xmm4         /* w    */
        vmovsd          32(%rdx), %xmm5         /* p    */
        vmovsd          48(%rdx), %xmm6         /* re   */
        vmulsd          %xmm2, %xmm1, %xmm7     /* rho*u */
        vmulsd          %xmm3, %xmm1, %xmm8     /* rho*v */
        vmulsd          %xmm4, %xmm1, %xmm9     /* rho*w */
        vmovsd          %xmm1, 0(%rsp)
        vmovsd          %xmm7, 8(%rsp)
        vmovsd          %xmm8, 16(%rsp)
        vmovsd          %xmm9, 24(%rsp)
        vmulsd          %xmm2, %xmm2, %xmm10
        vmulsd          %xmm3, %xmm3, %xmm11
        vmulsd          %xmm4, %xmm4, %xmm12
        vaddsd          %xmm11, %xmm10, %xmm10
        vaddsd          %xmm12, %xmm10, %xmm10
        vmulsd          .Lhalf(%rip), %xmm1, %xmm11
        vmulsd          %xmm11, %xmm10, %xmm10
        vaddsd          %xmm6, %xmm10, %xmm10   /* E_L */
        vmovsd          %xmm10, 32(%rsp)
        vmovsd          %xmm7, 40(%rsp)         /* F_L0 */
        vmulsd          %xmm2, %xmm7, %xmm11
        vaddsd          %xmm5, %xmm11, %xmm11
        vmovsd          %xmm11, 48(%rsp)        /* F_L1 */
        vmulsd          %xmm2, %xmm8, %xmm11
        vmovsd          %xmm11, 56(%rsp)        /* F_L2 */
        vmulsd          %xmm2, %xmm9, %xmm11
        vmovsd          %xmm11, 64(%rsp)        /* F_L3 */
        vaddsd          %xmm5, %xmm10, %xmm11
        vmulsd          %xmm2, %xmm11, %xmm11
        vmovsd          %xmm11, 72(%rsp)        /* F_L4 */

        /* ---- U_R and F_R --------------------------------------------- */
        vmovsd          (%rsi), %xmm1
        vmovsd          8(%rsi), %xmm2
        vmovsd          16(%rsi), %xmm3
        vmovsd          24(%rsi), %xmm4
        vmovsd          32(%rsi), %xmm5
        vmovsd          48(%rsi), %xmm6
        vmulsd          %xmm2, %xmm1, %xmm7
        vmulsd          %xmm3, %xmm1, %xmm8
        vmulsd          %xmm4, %xmm1, %xmm9
        vmovsd          %xmm1, 80(%rsp)
        vmovsd          %xmm7, 88(%rsp)
        vmovsd          %xmm8, 96(%rsp)
        vmovsd          %xmm9, 104(%rsp)
        vmulsd          %xmm2, %xmm2, %xmm10
        vmulsd          %xmm3, %xmm3, %xmm11
        vmulsd          %xmm4, %xmm4, %xmm12
        vaddsd          %xmm11, %xmm10, %xmm10
        vaddsd          %xmm12, %xmm10, %xmm10
        vmulsd          .Lhalf(%rip), %xmm1, %xmm11
        vmulsd          %xmm11, %xmm10, %xmm10
        vaddsd          %xmm6, %xmm10, %xmm10   /* E_R */
        vmovsd          %xmm10, 112(%rsp)
        vmovsd          %xmm7, 120(%rsp)        /* F_R0 */
        vmulsd          %xmm2, %xmm7, %xmm11
        vaddsd          %xmm5, %xmm11, %xmm11
        vmovsd          %xmm11, 128(%rsp)       /* F_R1 */
        vmulsd          %xmm2, %xmm8, %xmm11
        vmovsd          %xmm11, 136(%rsp)       /* F_R2 */
        vmulsd          %xmm2, %xmm9, %xmm11
        vmovsd          %xmm11, 144(%rsp)       /* F_R3 */
        vaddsd          %xmm5, %xmm10, %xmm11
        vmulsd          %xmm2, %xmm11, %xmm11
        vmovsd          %xmm11, 152(%rsp)       /* F_R4 */

        /* ---- solver selection (hybrid && (shock[f] || shock[f+1])) ---- */
        testq           %r8, %r8
        je              .Lhllc
        movq            (%rcx), %r10
        orq             8(%rcx), %r10
        je              .Lhllc

        /* ---- HLLE ---------------------------------------------------- */
        vmovsd          160(%rsp), %xmm1        /* SL */
        vmovsd          168(%rsp), %xmm2        /* SR */
        vxorpd          %xmm15, %xmm15, %xmm15
        vcomisd         %xmm15, %xmm1
        ja              .LcopyL                 /* SL > 0  -> F_L */
        vcomisd         %xmm15, %xmm2
        jb              .LcopyR                 /* SR < 0  -> F_R */

        vmulsd          %xmm2, %xmm1, %xmm3     /* SL*SR */
        vsubsd          %xmm1, %xmm2, %xmm4     /* SR - SL */

        vmovsd          40(%rsp), %xmm5
        vmulsd          %xmm2, %xmm5, %xmm5
        vmovsd          120(%rsp), %xmm6
        vmulsd          %xmm1, %xmm6, %xmm6
        vsubsd          %xmm6, %xmm5, %xmm5
        vmovsd          80(%rsp), %xmm6
        vsubsd          0(%rsp), %xmm6, %xmm6
        vmulsd          %xmm3, %xmm6, %xmm6
        vaddsd          %xmm6, %xmm5, %xmm5
        vdivsd          %xmm4, %xmm5, %xmm5
        vmovsd          %xmm5, 0(%r9)

        vmovsd          48(%rsp), %xmm5
        vmulsd          %xmm2, %xmm5, %xmm5
        vmovsd          128(%rsp), %xmm6
        vmulsd          %xmm1, %xmm6, %xmm6
        vsubsd          %xmm6, %xmm5, %xmm5
        vmovsd          88(%rsp), %xmm6
        vsubsd          8(%rsp), %xmm6, %xmm6
        vmulsd          %xmm3, %xmm6, %xmm6
        vaddsd          %xmm6, %xmm5, %xmm5
        vdivsd          %xmm4, %xmm5, %xmm5
        vmovsd          %xmm5, 8(%r9)

        vmovsd          56(%rsp), %xmm5
        vmulsd          %xmm2, %xmm5, %xmm5
        vmovsd          136(%rsp), %xmm6
        vmulsd          %xmm1, %xmm6, %xmm6
        vsubsd          %xmm6, %xmm5, %xmm5
        vmovsd          96(%rsp), %xmm6
        vsubsd          16(%rsp), %xmm6, %xmm6
        vmulsd          %xmm3, %xmm6, %xmm6
        vaddsd          %xmm6, %xmm5, %xmm5
        vdivsd          %xmm4, %xmm5, %xmm5
        vmovsd          %xmm5, 16(%r9)

        vmovsd          64(%rsp), %xmm5
        vmulsd          %xmm2, %xmm5, %xmm5
        vmovsd          144(%rsp), %xmm6
        vmulsd          %xmm1, %xmm6, %xmm6
        vsubsd          %xmm6, %xmm5, %xmm5
        vmovsd          104(%rsp), %xmm6
        vsubsd          24(%rsp), %xmm6, %xmm6
        vmulsd          %xmm3, %xmm6, %xmm6
        vaddsd          %xmm6, %xmm5, %xmm5
        vdivsd          %xmm4, %xmm5, %xmm5
        vmovsd          %xmm5, 24(%r9)

        vmovsd          72(%rsp), %xmm5
        vmulsd          %xmm2, %xmm5, %xmm5
        vmovsd          152(%rsp), %xmm6
        vmulsd          %xmm1, %xmm6, %xmm6
        vsubsd          %xmm6, %xmm5, %xmm5
        vmovsd          112(%rsp), %xmm6
        vsubsd          32(%rsp), %xmm6, %xmm6
        vmulsd          %xmm3, %xmm6, %xmm6
        vaddsd          %xmm6, %xmm5, %xmm5
        vdivsd          %xmm4, %xmm5, %xmm5
        vmovsd          %xmm5, 32(%r9)

        jmp             .Lnext

        /* ---- HLLC ---------------------------------------------------- */
.Lhllc:
        vxorpd          %xmm15, %xmm15, %xmm15
        vmovsd          160(%rsp), %xmm1        /* SL */
        vcomisd         %xmm15, %xmm1
        jae             .LcopyL                 /* SL >= 0 -> F_L */

        vmovsd          168(%rsp), %xmm2        /* SR */
        vmovsd          8(%rdx), %xmm3          /* u_L */
        vmovsd          8(%rsi), %xmm4          /* u_R */
        vmovsd          (%rdx), %xmm5           /* rho_L */
        vmovsd          (%rsi), %xmm6           /* rho_R */
        vsubsd          %xmm4, %xmm2, %xmm7     /* SR - u_R */
        vsubsd          %xmm3, %xmm1, %xmm8     /* SL - u_L */
        vmulsd          %xmm7, %xmm6, %xmm9     /* A = rho_R*(SR-u_R) */
        vmulsd          %xmm8, %xmm5, %xmm10    /* B = rho_L*(SL-u_L) */
        vmulsd          %xmm4, %xmm9, %xmm11    /* A*u_R */
        vmulsd          %xmm3, %xmm10, %xmm12   /* B*u_L */
        vsubsd          %xmm12, %xmm11, %xmm11
        vaddsd          32(%rdx), %xmm11, %xmm11  /* + p_L */
        vsubsd          32(%rsi), %xmm11, %xmm11  /* - p_R */
        vsubsd          %xmm10, %xmm9, %xmm9      /* den = A - B */
        vdivsd          %xmm9, %xmm11, %xmm11     /* qs */
        vsubsd          %xmm3, %xmm11, %xmm12     /* qs - u_L */
        vmulsd          %xmm12, %xmm10, %xmm12    /* B*(qs-u_L) */
        vaddsd          32(%rdx), %xmm12, %xmm12  /* ps */

        vxorpd          %xmm15, %xmm15, %xmm15
        vcomisd         %xmm15, %xmm11
        jae             .LuseL                  /* qs >= 0 -> K = L */
        vcomisd         %xmm15, %xmm2
        jb              .LcopyR                 /* SR < 0 -> F_R */

        movq            %rsi, %r10              /* K = R */
        movq            $80, %r11
        vmovapd         %xmm2, %xmm13           /* S = SR */
        jmp             .Lkflux
.LuseL:
        movq            %rdx, %r10              /* K = L */
        xorq            %r11, %r11
        vmovapd         %xmm1, %xmm13           /* S = SL */

        /* ---- HLLC star state and flux -------------------------------- */
.Lkflux:
        vmovsd          8(%r10), %xmm1          /* u_K */
        vsubsd          %xmm11, %xmm13, %xmm2   /* d = S - qs */
        vsubsd          %xmm1, %xmm13, %xmm3    /* S - u_K */
        vdivsd          %xmm2, %xmm3, %xmm4     /* t = (S-u_K)/d */

        vmovsd          (%r10), %xmm5           /* rho_K */
        vmulsd          %xmm4, %xmm5, %xmm6     /* Us0 = rho_K*t */
        vmovsd          %xmm6, 176(%rsp)
        vmulsd          %xmm11, %xmm6, %xmm7    /* Us1 = Us0*qs */
        vmovsd          %xmm7, 184(%rsp)
        vmulsd          16(%r10), %xmm6, %xmm8  /* Us2 = rho_K*v_K*t */
        vmovsd          %xmm8, 192(%rsp)
        vmulsd          24(%r10), %xmm6, %xmm9  /* Us3 = rho_K*w_K*t */
        vmovsd          %xmm9, 200(%rsp)

        vmovsd          32(%rsp,%r11), %xmm10   /* E_K = U_K[4] */
        vmulsd          %xmm4, %xmm10, %xmm10   /* E_K*t */
        vmulsd          %xmm12, %xmm11, %xmm15  /* ps*qs */
        vmovsd          32(%r10), %xmm14        /* p_K */
        vmulsd          %xmm1, %xmm14, %xmm14   /* p_K*u_K */
        vsubsd          %xmm14, %xmm15, %xmm15
        vdivsd          %xmm2, %xmm15, %xmm15   /* (ps*qs - p_K*u_K)/d */
        vaddsd          %xmm15, %xmm10, %xmm10  /* Us4 */
        vmovsd          %xmm10, 208(%rsp)

        vmovsd          176(%rsp), %xmm1
        vsubsd          0(%rsp,%r11), %xmm1, %xmm1
        vmulsd          %xmm13, %xmm1, %xmm1
        vaddsd          40(%rsp,%r11), %xmm1, %xmm1
        vmovsd          %xmm1, 0(%r9)

        vmovsd          184(%rsp), %xmm1
        vsubsd          8(%rsp,%r11), %xmm1, %xmm1
        vmulsd          %xmm13, %xmm1, %xmm1
        vaddsd          48(%rsp,%r11), %xmm1, %xmm1
        vmovsd          %xmm1, 8(%r9)

        vmovsd          192(%rsp), %xmm1
        vsubsd          16(%rsp,%r11), %xmm1, %xmm1
        vmulsd          %xmm13, %xmm1, %xmm1
        vaddsd          56(%rsp,%r11), %xmm1, %xmm1
        vmovsd          %xmm1, 16(%r9)

        vmovsd          200(%rsp), %xmm1
        vsubsd          24(%rsp,%r11), %xmm1, %xmm1
        vmulsd          %xmm13, %xmm1, %xmm1
        vaddsd          64(%rsp,%r11), %xmm1, %xmm1
        vmovsd          %xmm1, 24(%r9)

        vmovsd          208(%rsp), %xmm1
        vsubsd          32(%rsp,%r11), %xmm1, %xmm1
        vmulsd          %xmm13, %xmm1, %xmm1
        vaddsd          72(%rsp,%r11), %xmm1, %xmm1
        vmovsd          %xmm1, 32(%r9)

        jmp             .Lnext

        /* ---- copy F_L ------------------------------------------------ */
.LcopyL:
        vmovsd          40(%rsp), %xmm1
        vmovsd          %xmm1, 0(%r9)
        vmovsd          48(%rsp), %xmm1
        vmovsd          %xmm1, 8(%r9)
        vmovsd          56(%rsp), %xmm1
        vmovsd          %xmm1, 16(%r9)
        vmovsd          64(%rsp), %xmm1
        vmovsd          %xmm1, 24(%r9)
        vmovsd          72(%rsp), %xmm1
        vmovsd          %xmm1, 32(%r9)
        jmp             .Lnext

        /* ---- copy F_R ------------------------------------------------ */
.LcopyR:
        vmovsd          120(%rsp), %xmm1
        vmovsd          %xmm1, 0(%r9)
        vmovsd          128(%rsp), %xmm1
        vmovsd          %xmm1, 8(%r9)
        vmovsd          136(%rsp), %xmm1
        vmovsd          %xmm1, 16(%r9)
        vmovsd          144(%rsp), %xmm1
        vmovsd          %xmm1, 24(%r9)
        vmovsd          152(%rsp), %xmm1
        vmovsd          %xmm1, 32(%r9)
        jmp             .Lnext

        /* ---- degenerate input : write zero flux ---------------------- */
.Lzero:
        vxorpd          %xmm15, %xmm15, %xmm15
        vmovsd          %xmm15, 0(%r9)
        vmovsd          %xmm15, 8(%r9)
        vmovsd          %xmm15, 16(%r9)
        vmovsd          %xmm15, 24(%r9)
        vmovsd          %xmm15, 32(%r9)

        /* ---- advance to the next face -------------------------------- */
.Lnext:
        addq            $56, %rdx               /* next L state (qp) */
        addq            $56, %rsi               /* next R state (qm) */
        addq            $8, %rcx                /* next shock entry  */
        addq            $40, %r9                /* next flux face    */
        decq            %rdi
        jne             .Lface

        addq            $256, %rsp
        ret

        .size           spark_riemann, .-spark_riemann

        .section        .note.GNU-stack,"",@progbits
