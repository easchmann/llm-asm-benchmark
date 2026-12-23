/*
 *  ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *              double tiny, double smalldens, double smallpres,
 *              double cvisc, double *flux)
 *
 *  WENO5 variable-by-variable reconstruction + HLL / HLLC Riemann solver
 *  + optional quadratic artificial viscosity.
 *
 *  q   : n+6 cells (-3 .. n+2), 7 doubles/cell
 *        (rho, u, v, w, p, gamma, e)  -> cell i at q + 56*(i+3)
 *  shock : shock[i+1] = 0/1 flag of cell i  (n+2 entries)
 *  flux  : flux[5*f + v] for face f = 0..n  (mass, mx, my, mz, energy)
 *
 *  GNU as, AT&T syntax, System V AMD64 ABI, no external calls.
 */

        .text
        .p2align 4
        .globl  ni_faceflux
        .type   ni_faceflux, @function
ni_faceflux:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $0x208, %rsp

        movq    %rdi, %r12                /* n */
        leaq    112(%rsi), %r13           /* & q of cell -1  (56*(-1+3)) */
        leaq    -8(%rdx), %r14            /* & shock slot of cell -1 */
        leaq    -40(%r8), %r15            /* & flux slot of the face before face 0 */
        movsd   %xmm0, 0x170(%rsp)        /* tiny */
        movsd   %xmm1, 0x178(%rsp)        /* smalldens */
        movsd   %xmm2, 0x180(%rsp)        /* smallpres */
        movsd   %xmm3, 0x188(%rsp)        /* cvisc */
        movq    %rcx, 0x190(%rsp)         /* hybrid */
        leaq    2(%r12), %rbx             /* n+2 iterations : c = -1 .. n */
        movq    $1, %r10                  /* nonzero on the first iteration */

        .p2align 4
.Lloop:
/* ------------------------------------------------------------------ */
/*  step 1 : flattening coefficient of cell c                          */
/* ------------------------------------------------------------------ */
        movsd   88(%r13), %xmm0           /* p(c+1) */
        subsd   -24(%r13), %xmm0          /* p(c+1) - p(c-1) */
        andpd   .LC_absp(%rip), %xmm0     /* d */
        movsd   144(%r13), %xmm1          /* p(c+2) */
        subsd   -80(%r13), %xmm1          /* p(c+2) - p(c-2) */
        andpd   .LC_absp(%rip), %xmm1
        maxsd   .LC_1e99(%rip), %xmm1     /* |..|, but no less than 1e-99 */
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2              /* b */
        movsd   32(%r13), %xmm1           /* p(c) */
        mulsd   40(%r13), %xmm1           /* gamma(c) * p(c) */
        divsd   %xmm1, %xmm0              /* z */
        movsd   64(%r13), %xmm1           /* u(c+1) */
        comisd  8(%r13), %xmm1            /* u(c+1) ? u(c) */
        jae     .Lflat_one
        movsd   .LC_085(%rip), %xmm3
        subsd   %xmm2, %xmm3              /* 0.85 - b */
        divsd   .LC_010(%rip), %xmm3      /* / 0.10 */
        maxsd   .LC_zero(%rip), %xmm3     /* clamp to [0,1] */
        minsd   .LC_one(%rip), %xmm3
        movsd   .LC_075(%rip), %xmm4
        subsd   %xmm0, %xmm4              /* 0.75 - z */
        divsd   .LC_050(%rip), %xmm4      /* / 0.50 */
        minsd   .LC_one(%rip), %xmm4      /* capped at 1 */
        maxsd   %xmm4, %xmm3              /* larger of the two */
        minsd   .LC_one(%rip), %xmm3      /* capped at 1 */
        jmp     .Lflat_done
.Lflat_one:
        movsd   .LC_one(%rip), %xmm3
.Lflat_done:
        movsd   %xmm3, 0x160(%rsp)        /* coeff */
        movsd   .LC_one(%rip), %xmm5
        subsd   %xmm3, %xmm5
        movsd   %xmm5, 0x168(%rsp)        /* 1 - coeff */

/* ------------------------------------------------------------------ */
/*  step 2 : WENO5 reconstruction of all 7 variables of cell c         */
/* ------------------------------------------------------------------ */
        xorl    %ecx, %ecx
.Lvar:
        movsd   -112(%r13,%rcx,8), %xmm0  /* s0 */
        movsd   -56(%r13,%rcx,8),  %xmm1  /* s1 */
        movsd   0(%r13,%rcx,8),    %xmm2  /* s2 */
        movsd   56(%r13,%rcx,8),   %xmm3  /* s3 */
        movsd   112(%r13,%rcx,8),  %xmm4  /* s4 */

        /* b1 = 13/12 (s0-2s1+s2)^2 + 1/4 (s0-4s1+3s2)^2 */
        movapd  %xmm1, %xmm5
        addsd   %xmm1, %xmm5              /* 2 s1 */
        movapd  %xmm0, %xmm6
        subsd   %xmm5, %xmm6              /* s0 - 2 s1 */
        addsd   %xmm2, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .LC_13_12(%rip), %xmm6
        addsd   %xmm5, %xmm5              /* 4 s1 */
        movapd  %xmm0, %xmm7
        subsd   %xmm5, %xmm7              /* s0 - 4 s1 */
        movapd  %xmm2, %xmm5
        addsd   %xmm2, %xmm5              /* 2 s2 */
        addsd   %xmm2, %xmm5              /* 3 s2 */
        addsd   %xmm5, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   .LC_quarter(%rip), %xmm7
        addsd   %xmm7, %xmm6
        movapd  %xmm6, %xmm8              /* b1 */

        /* b2 = 13/12 (s1-2s2+s3)^2 + 1/4 (s1-s3)^2 */
        movapd  %xmm2, %xmm5
        addsd   %xmm2, %xmm5              /* 2 s2 */
        movapd  %xmm1, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm3, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .LC_13_12(%rip), %xmm6
        movapd  %xmm1, %xmm7
        subsd   %xmm3, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   .LC_quarter(%rip), %xmm7
        addsd   %xmm7, %xmm6
        movapd  %xmm6, %xmm9              /* b2 */

        /* b3 = 13/12 (s2-2s3+s4)^2 + 1/4 (3s2-4s3+s4)^2 */
        movapd  %xmm3, %xmm5
        addsd   %xmm3, %xmm5              /* 2 s3 */
        movapd  %xmm2, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm4, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .LC_13_12(%rip), %xmm6
        movapd  %xmm2, %xmm7
        addsd   %xmm2, %xmm7              /* 2 s2 */
        addsd   %xmm2, %xmm7              /* 3 s2 */
        subsd   %xmm5, %xmm7              /* 3 s2 - 2 s3 */
        subsd   %xmm5, %xmm7              /* 3 s2 - 4 s3 */
        addsd   %xmm4, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   .LC_quarter(%rip), %xmm7
        addsd   %xmm7, %xmm6
        movapd  %xmm6, %xmm10             /* b3 */

        /* tau = |b1 - b3| , c_k = 1 + tau/(b_k + 1e-36) */
        movapd  %xmm8, %xmm5
        subsd   %xmm10, %xmm5
        andpd   .LC_absp(%rip), %xmm5     /* tau */
        movapd  %xmm5, %xmm6
        addsd   .LC_eps(%rip), %xmm8
        divsd   %xmm8, %xmm6
        addsd   .LC_one(%rip), %xmm6
        movapd  %xmm6, %xmm13             /* c1 */
        movapd  %xmm5, %xmm6
        addsd   .LC_eps(%rip), %xmm9
        divsd   %xmm9, %xmm6
        addsd   .LC_one(%rip), %xmm6
        movapd  %xmm6, %xmm14             /* c2 */
        movapd  %xmm5, %xmm6
        addsd   .LC_eps(%rip), %xmm10
        divsd   %xmm10, %xmm6
        addsd   .LC_one(%rip), %xmm6
        movapd  %xmm6, %xmm15             /* c3 */

        /* ---- right face value ---- */
        /* A = (2 s0 - 7 s1 + 11 s2)/6 */
        movapd  %xmm0, %xmm5
        addsd   %xmm0, %xmm5              /* 2 s0 */
        movapd  %xmm1, %xmm8
        mulsd   .LC_seven(%rip), %xmm8    /* 7 s1 */
        subsd   %xmm8, %xmm5
        movapd  %xmm2, %xmm8
        mulsd   .LC_eleven(%rip), %xmm8   /* 11 s2 */
        addsd   %xmm8, %xmm5
        mulsd   .LC_sixth(%rip), %xmm5    /* A */
        /* B = (-s1 + 5 s2 + 2 s3)/6 */
        movapd  %xmm2, %xmm6
        mulsd   .LC_five(%rip), %xmm6     /* 5 s2 */
        subsd   %xmm1, %xmm6              /* -s1 + 5 s2 */
        movapd  %xmm3, %xmm8
        addsd   %xmm3, %xmm8              /* 2 s3 */
        addsd   %xmm8, %xmm6
        mulsd   .LC_sixth(%rip), %xmm6    /* B */
        /* C = (2 s2 + 5 s3 - s4)/6 */
        movapd  %xmm3, %xmm7
        mulsd   .LC_five(%rip), %xmm7     /* 5 s3 */
        movapd  %xmm2, %xmm8
        addsd   %xmm2, %xmm8              /* 2 s2 */
        addsd   %xmm8, %xmm7
        subsd   %xmm4, %xmm7
        mulsd   .LC_sixth(%rip), %xmm7    /* C */
        /* weights 0.1 c1 , 0.6 c2 , 0.3 c3 */
        movapd  %xmm13, %xmm8
        mulsd   .LC_w01(%rip), %xmm8
        movapd  %xmm14, %xmm9
        mulsd   .LC_w06(%rip), %xmm9
        movapd  %xmm15, %xmm10
        mulsd   .LC_w03(%rip), %xmm10
        movapd  %xmm8, %xmm11
        addsd   %xmm9, %xmm11
        addsd   %xmm10, %xmm11            /* normaliser */
        movapd  %xmm5, %xmm12
        mulsd   %xmm8, %xmm12
        movapd  %xmm6, %xmm8
        mulsd   %xmm9, %xmm8
        addsd   %xmm8, %xmm12
        movapd  %xmm7, %xmm8
        mulsd   %xmm10, %xmm8
        addsd   %xmm8, %xmm12
        divsd   %xmm11, %xmm12            /* R */

        /* ---- left face value ---- */
        /* A2 = (-s0 + 5 s1 + 2 s2)/6 */
        movapd  %xmm1, %xmm5
        mulsd   .LC_five(%rip), %xmm5     /* 5 s1 */
        subsd   %xmm0, %xmm5              /* -s0 + 5 s1 */
        movapd  %xmm2, %xmm8
        addsd   %xmm2, %xmm8              /* 2 s2 */
        addsd   %xmm8, %xmm5
        mulsd   .LC_sixth(%rip), %xmm5
        /* B2 = (2 s1 + 5 s2 - s3)/6 */
        movapd  %xmm2, %xmm6
        mulsd   .LC_five(%rip), %xmm6     /* 5 s2 */
        movapd  %xmm1, %xmm8
        addsd   %xmm1, %xmm8              /* 2 s1 */
        addsd   %xmm8, %xmm6
        subsd   %xmm3, %xmm6
        mulsd   .LC_sixth(%rip), %xmm6
        /* C2 = (11 s2 - 7 s3 + 2 s4)/6 */
        movapd  %xmm2, %xmm7
        mulsd   .LC_eleven(%rip), %xmm7   /* 11 s2 */
        movapd  %xmm3, %xmm8
        mulsd   .LC_seven(%rip), %xmm8    /* 7 s3 */
        subsd   %xmm8, %xmm7
        movapd  %xmm4, %xmm8
        addsd   %xmm4, %xmm8              /* 2 s4 */
        addsd   %xmm8, %xmm7
        mulsd   .LC_sixth(%rip), %xmm7
        /* weights 0.3 c1 , 0.6 c2 , 0.1 c3 */
        movapd  %xmm13, %xmm8
        mulsd   .LC_w03(%rip), %xmm8
        movapd  %xmm14, %xmm9
        mulsd   .LC_w06(%rip), %xmm9
        movapd  %xmm15, %xmm10
        mulsd   .LC_w01(%rip), %xmm10
        movapd  %xmm8, %xmm11
        addsd   %xmm9, %xmm11
        addsd   %xmm10, %xmm11
        movapd  %xmm5, %xmm13
        mulsd   %xmm8, %xmm13
        movapd  %xmm6, %xmm8
        mulsd   %xmm9, %xmm8
        addsd   %xmm8, %xmm13
        movapd  %xmm7, %xmm8
        mulsd   %xmm10, %xmm8
        addsd   %xmm8, %xmm13
        divsd   %xmm11, %xmm13            /* L */

        /* ---- mixing with the cell value and monotonicity ---- */
        mulsd   0x160(%rsp), %xmm12       /* coeff * R */
        mulsd   0x160(%rsp), %xmm13       /* coeff * L */
        movsd   0x168(%rsp), %xmm6
        mulsd   %xmm2, %xmm6              /* (1-coeff) * s2 */
        addsd   %xmm6, %xmm12
        addsd   %xmm6, %xmm13

        movapd  %xmm12, %xmm5
        subsd   %xmm2, %xmm5              /* R - s2 */
        movapd  %xmm2, %xmm6
        subsd   %xmm13, %xmm6             /* s2 - L */
        mulsd   %xmm6, %xmm5
        comisd  .LC_zero(%rip), %xmm5
        ja      .Lstore_val
        movapd  %xmm2, %xmm12             /* both become s2 */
        movapd  %xmm2, %xmm13
.Lstore_val:
        movsd   %xmm12, 0x00(%rsp,%rcx,8) /* right face value */
        movsd   %xmm13, 0x40(%rsp,%rcx,8) /* left  face value */

        incl    %ecx
        cmpl    $7, %ecx
        jb      .Lvar

        /* density / pressure floors */
        movsd   0x178(%rsp), %xmm0        /* smalldens */
        movsd   0x00(%rsp), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, 0x00(%rsp)
        movsd   0x40(%rsp), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, 0x40(%rsp)
        movsd   0x180(%rsp), %xmm0        /* smallpres */
        movsd   0x20(%rsp), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, 0x20(%rsp)
        movsd   0x60(%rsp), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, 0x60(%rsp)

/* ------------------------------------------------------------------ */
/*  step 3 : Riemann solver at face c  (left = R(c-1), right = L(c))   */
/* ------------------------------------------------------------------ */
        testq   %r10, %r10
        jnz     .Lnext                    /* no face for c = -1 */

        /* if min of the 4 densities/pressures < tiny -> zero flux */
        movsd   0x80(%rsp), %xmm0
        minsd   0x40(%rsp), %xmm0
        minsd   0xA0(%rsp), %xmm0
        minsd   0x60(%rsp), %xmm0
        comisd  0x170(%rsp), %xmm0
        jb      .Lzero_flux

        /* ---- per side : sound speed, conserved vector, physical flux ---- */
        leaq    0x80(%rsp), %rsi          /* side 0 : left  state */
        leaq    0xC0(%rsp), %rdi          /* U of side */
        leaq    0x110(%rsp), %r8          /* F of side */
        xorl    %ecx, %ecx
.Lside:
        movsd   0(%rsi), %xmm0            /* rho */
        movsd   8(%rsi), %xmm1            /* u */
        movsd   16(%rsi), %xmm2           /* v */
        movsd   24(%rsi), %xmm3           /* w */
        movsd   32(%rsi), %xmm4           /* p */
        movsd   40(%rsi), %xmm5           /* gamma */
        movsd   48(%rsi), %xmm6           /* e */
        movapd  %xmm5, %xmm7
        mulsd   %xmm4, %xmm7
        divsd   %xmm0, %xmm7
        sqrtsd  %xmm7, %xmm7              /* sound speed */
        movsd   %xmm7, 0x1A0(%rsp,%rcx,8)
        movsd   %xmm0, 0(%rdi)            /* U0 = rho */
        movapd  %xmm1, %xmm7
        mulsd   %xmm0, %xmm7
        movsd   %xmm7, 8(%rdi)            /* U1 = rho u */
        movapd  %xmm2, %xmm8
        mulsd   %xmm0, %xmm8
        movsd   %xmm8, 16(%rdi)           /* U2 */
        movapd  %xmm3, %xmm9
        mulsd   %xmm0, %xmm9
        movsd   %xmm9, 24(%rdi)           /* U3 */
        movapd  %xmm1, %xmm10
        mulsd   %xmm1, %xmm10             /* u^2 */
        movapd  %xmm2, %xmm11
        mulsd   %xmm2, %xmm11
        addsd   %xmm11, %xmm10
        movapd  %xmm3, %xmm11
        mulsd   %xmm3, %xmm11
        addsd   %xmm11, %xmm10
        mulsd   %xmm0, %xmm10
        mulsd   .LC_half(%rip), %xmm10
        addsd   %xmm6, %xmm10
        movsd   %xmm10, 32(%rdi)          /* U4 = 0.5 rho (u^2+v^2+w^2) + e */
        movsd   %xmm7, 0(%r8)             /* F0 = rho u */
        movapd  %xmm7, %xmm10
        mulsd   %xmm1, %xmm10
        addsd   %xmm4, %xmm10
        movsd   %xmm10, 8(%r8)            /* F1 = rho u^2 + p */
        movapd  %xmm8, %xmm10
        mulsd   %xmm1, %xmm10
        movsd   %xmm10, 16(%r8)           /* F2 */
        movapd  %xmm9, %xmm10
        mulsd   %xmm1, %xmm10
        movsd   %xmm10, 24(%r8)           /* F3 */
        movsd   32(%rdi), %xmm10
        addsd   %xmm4, %xmm10
        mulsd   %xmm1, %xmm10
        movsd   %xmm10, 32(%r8)           /* F4 = (E+p) u */
        subq    $0x40, %rsi               /* side 1 : right state */
        addq    $0x28, %rdi
        addq    $0x28, %r8
        incl    %ecx
        cmpl    $2, %ecx
        jb      .Lside

        /* SL, SR (Davis estimates) */
        movsd   0x88(%rsp), %xmm0         /* uL */
        subsd   0x1A0(%rsp), %xmm0        /* - aL */
        movsd   0x48(%rsp), %xmm1         /* uR */
        subsd   0x1A8(%rsp), %xmm1        /* - aR */
        minsd   %xmm1, %xmm0
        movsd   %xmm0, 0x1B0(%rsp)        /* SL */
        movsd   0x88(%rsp), %xmm0
        addsd   0x1A0(%rsp), %xmm0
        movsd   0x48(%rsp), %xmm1
        addsd   0x1A8(%rsp), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, 0x1B8(%rsp)        /* SR */

        /* branch selection */
        cmpl    $0, 0x190(%rsp)           /* hybrid */
        je      .Lstd
        movq    (%r14), %rax              /* shock of cell c-1 */
        orq     8(%r14), %rax             /* shock of cell c */
        jz      .Lstd
        movsd   0x1B0(%rsp), %xmm0
        comisd  .LC_zero(%rip), %xmm0
        ja      .LuseFL                   /* SL > 0 */
        movsd   0x1B8(%rsp), %xmm0
        comisd  .LC_zero(%rip), %xmm0
        jb      .LuseFR                   /* SR < 0 */
        jmp     .Lhll
.Lstd:
        movsd   0x1B0(%rsp), %xmm0
        comisd  .LC_zero(%rip), %xmm0
        jae     .LuseFL                   /* SL >= 0 */
        movsd   0x1B8(%rsp), %xmm0
        comisd  .LC_zero(%rip), %xmm0
        jb      .LuseFR                   /* SR < 0 */

/* ---- HLLC ---- */
.Lhllc:
        movsd   0x1B0(%rsp), %xmm0
        subsd   0x88(%rsp), %xmm0         /* SL - uL */
        mulsd   0x80(%rsp), %xmm0         /* mL */
        movsd   0x1B8(%rsp), %xmm1
        subsd   0x48(%rsp), %xmm1         /* SR - uR */
        mulsd   0x40(%rsp), %xmm1         /* mR */
        movapd  %xmm1, %xmm2
        mulsd   0x48(%rsp), %xmm2         /* mR uR */
        movapd  %xmm0, %xmm3
        mulsd   0x88(%rsp), %xmm3         /* mL uL */
        subsd   %xmm3, %xmm2
        addsd   0xA0(%rsp), %xmm2         /* + pL */
        subsd   0x60(%rsp), %xmm2         /* - pR */
        movapd  %xmm1, %xmm3
        subsd   %xmm0, %xmm3              /* mR - mL */
        divsd   %xmm3, %xmm2              /* qs */
        movsd   %xmm2, 0x1C0(%rsp)
        movapd  %xmm2, %xmm3
        subsd   0x88(%rsp), %xmm3         /* qs - uL */
        mulsd   %xmm0, %xmm3
        addsd   0xA0(%rsp), %xmm3         /* ps */
        movsd   %xmm3, 0x1C8(%rsp)

        comisd  .LC_zero(%rip), %xmm2     /* qs ? 0 */
        jae     .Lhllc_left
        leaq    0x40(%rsp), %rsi          /* right side */
        leaq    0xE8(%rsp), %rdi
        leaq    0x138(%rsp), %r8
        movsd   0x1B8(%rsp), %xmm4        /* S = SR */
        movsd   %xmm4, 0x1D0(%rsp)
        jmp     .Lhllc_calc
.Lhllc_left:
        leaq    0x80(%rsp), %rsi          /* left side */
        leaq    0xC0(%rsp), %rdi
        leaq    0x110(%rsp), %r8
        movsd   0x1B0(%rsp), %xmm4        /* S = SL */
        movsd   %xmm4, 0x1D0(%rsp)
.Lhllc_calc:
        movsd   0x1D0(%rsp), %xmm0        /* S */
        movapd  %xmm0, %xmm1
        subsd   8(%rsi), %xmm1            /* k = S - u */
        movapd  %xmm0, %xmm2
        subsd   0x1C0(%rsp), %xmm2        /* d = S - qs */
        movsd   0(%rsi), %xmm3
        mulsd   %xmm1, %xmm3
        divsd   %xmm2, %xmm3              /* U*0 = rho k / d */
        movapd  %xmm3, %xmm4
        mulsd   0x1C0(%rsp), %xmm4        /* U*1 = U*0 qs */
        movsd   16(%rsi), %xmm5
        mulsd   %xmm1, %xmm5
        mulsd   0(%rsi), %xmm5
        divsd   %xmm2, %xmm5              /* U*2 = rho v k / d */
        movsd   24(%rsi), %xmm6
        mulsd   %xmm1, %xmm6
        mulsd   0(%rsi), %xmm6
        divsd   %xmm2, %xmm6              /* U*3 = rho w k / d */
        movsd   32(%rdi), %xmm7
        mulsd   %xmm1, %xmm7              /* E k */
        movsd   0x1C8(%rsp), %xmm8
        mulsd   0x1C0(%rsp), %xmm8        /* ps qs */
        addsd   %xmm8, %xmm7
        movsd   32(%rsi), %xmm8
        mulsd   8(%rsi), %xmm8            /* p u */
        subsd   %xmm8, %xmm7
        divsd   %xmm2, %xmm7              /* U*4 */
        /* flux = F + S (U* - U) */
        movsd   0(%r8), %xmm9
        subsd   0(%rdi), %xmm3
        mulsd   %xmm0, %xmm3
        addsd   %xmm3, %xmm9
        movsd   %xmm9, 0(%r15)
        movsd   8(%r8), %xmm9
        subsd   8(%rdi), %xmm4
        mulsd   %xmm0, %xmm4
        addsd   %xmm4, %xmm9
        movsd   %xmm9, 8(%r15)
        movsd   16(%r8), %xmm9
        subsd   16(%rdi), %xmm5
        mulsd   %xmm0, %xmm5
        addsd   %xmm5, %xmm9
        movsd   %xmm9, 16(%r15)
        movsd   24(%r8), %xmm9
        subsd   24(%rdi), %xmm6
        mulsd   %xmm0, %xmm6
        addsd   %xmm6, %xmm9
        movsd   %xmm9, 24(%r15)
        movsd   32(%r8), %xmm9
        subsd   32(%rdi), %xmm7
        mulsd   %xmm0, %xmm7
        addsd   %xmm7, %xmm9
        movsd   %xmm9, 32(%r15)
        jmp     .Lvisc

/* ---- HLL (hybrid, shocked face) ---- */
.Lhll:
        movsd   0x1B8(%rsp), %xmm10       /* SR */
        movsd   0x1B0(%rsp), %xmm11       /* SL */
        movapd  %xmm10, %xmm12
        subsd   %xmm11, %xmm12            /* SR - SL */
        movapd  %xmm10, %xmm13
        mulsd   %xmm11, %xmm13            /* SR * SL */
        xorl    %ecx, %ecx
.Lhlli:
        movsd   0x110(%rsp,%rcx,8), %xmm0
        mulsd   %xmm10, %xmm0             /* SR * FL */
        movsd   0x138(%rsp,%rcx,8), %xmm1
        mulsd   %xmm11, %xmm1             /* SL * FR */
        subsd   %xmm1, %xmm0
        movsd   0xE8(%rsp,%rcx,8), %xmm1
        subsd   0xC0(%rsp,%rcx,8), %xmm1  /* UR - UL */
        mulsd   %xmm13, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm12, %xmm0
        movsd   %xmm0, (%r15,%rcx,8)
        incl    %ecx
        cmpl    $5, %ecx
        jb      .Lhlli
        jmp     .Lvisc

/* ---- copy the selected one-sided flux ---- */
.LuseFL:
        xorl    %ecx, %ecx
.LcopyFL:
        movsd   0x110(%rsp,%rcx,8), %xmm0
        movsd   %xmm0, (%r15,%rcx,8)
        incl    %ecx
        cmpl    $5, %ecx
        jb      .LcopyFL
        jmp     .Lvisc
.LuseFR:
        xorl    %ecx, %ecx
.LcopyFR:
        movsd   0x138(%rsp,%rcx,8), %xmm0
        movsd   %xmm0, (%r15,%rcx,8)
        incl    %ecx
        cmpl    $5, %ecx
        jb      .LcopyFR
        jmp     .Lvisc
.Lzero_flux:
        xorl    %ecx, %ecx
        xorpd   %xmm0, %xmm0
.LzeroZ:
        movsd   %xmm0, (%r15,%rcx,8)
        incl    %ecx
        cmpl    $5, %ecx
        jb      .LzeroZ

/* ------------------------------------------------------------------ */
/*  step 4 : artificial viscosity                                     */
/* ------------------------------------------------------------------ */
.Lvisc:
        movsd   0x188(%rsp), %xmm0        /* cvisc */
        comisd  .LC_zero(%rip), %xmm0
        je      .Lnext
        movsd   -48(%r13), %xmm1          /* uA */
        subsd   8(%r13), %xmm1            /* uA - uB */
        maxsd   .LC_zero(%rip), %xmm1
        mulsd   %xmm0, %xmm1              /* nu */
        /* component 0 : rhoA - rhoB */
        movsd   -56(%r13), %xmm2
        subsd   0(%r13), %xmm2
        mulsd   %xmm1, %xmm2
        addsd   (%r15), %xmm2
        movsd   %xmm2, (%r15)
        /* components 1..3 : rho * velocity differences */
        movl    $1, %ecx
.Lvisc_k:
        movsd   -56(%r13), %xmm2
        mulsd   -56(%r13,%rcx,8), %xmm2
        movsd   0(%r13), %xmm3
        mulsd   0(%r13,%rcx,8), %xmm3
        subsd   %xmm3, %xmm2
        mulsd   %xmm1, %xmm2
        addsd   (%r15,%rcx,8), %xmm2
        movsd   %xmm2, (%r15,%rcx,8)
        incl    %ecx
        cmpl    $4, %ecx
        jb      .Lvisc_k
        /* component 4 : total energy difference */
        movsd   -48(%r13), %xmm2          /* uA */
        mulsd   %xmm2, %xmm2
        movsd   -40(%r13), %xmm3          /* vA */
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        movsd   -32(%r13), %xmm3          /* wA */
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        mulsd   -56(%r13), %xmm2          /* rhoA */
        mulsd   .LC_half(%rip), %xmm2
        addsd   -8(%r13), %xmm2           /* + eA */
        movsd   8(%r13), %xmm3            /* uB */
        mulsd   %xmm3, %xmm3
        movsd   16(%r13), %xmm4           /* vB */
        mulsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm3
        movsd   24(%r13), %xmm4           /* wB */
        mulsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm3
        mulsd   0(%r13), %xmm3            /* rhoB */
        mulsd   .LC_half(%rip), %xmm3
        addsd   48(%r13), %xmm3           /* + eB */
        subsd   %xmm3, %xmm2
        mulsd   %xmm1, %xmm2
        addsd   32(%r15), %xmm2
        movsd   %xmm2, 32(%r15)

/* ------------------------------------------------------------------ */
/*  next cell                                                          */
/* ------------------------------------------------------------------ */
.Lnext:
        movupd  0x00(%rsp), %xmm0         /* save right state of cell c */
        movupd  %xmm0, 0x80(%rsp)
        movupd  0x10(%rsp), %xmm0
        movupd  %xmm0, 0x90(%rsp)
        movupd  0x20(%rsp), %xmm0
        movupd  %xmm0, 0xA0(%rsp)
        movsd   0x30(%rsp), %xmm0
        movsd   %xmm0, 0xB0(%rsp)
        xorq    %r10, %r10
        addq    $56, %r13
        addq    $40, %r15
        addq    $8, %r14
        decq    %rbx
        jnz     .Lloop

        addq    $0x208, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   ni_faceflux, .-ni_faceflux

        .section .rodata
        .p2align 4
.LC_absp:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .p2align 3
.LC_zero:       .double 0.0
.LC_one:        .double 1.0
.LC_half:       .double 0.5
.LC_quarter:    .double 0.25
.LC_13_12:      .double 1.0833333333333333333
.LC_sixth:      .double 0.1666666666666666667
.LC_1e99:       .double 1.0e-99
.LC_eps:        .double 1.0e-36
.LC_085:        .double 0.85
.LC_075:        .double 0.75
.LC_010:        .double 0.1
.LC_050:        .double 0.5
.LC_w01:        .double 0.1
.LC_w03:        .double 0.3
.LC_w06:        .double 0.6
.LC_five:       .double 5.0
.LC_seven:      .double 7.0
.LC_eleven:     .double 11.0
