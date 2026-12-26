/* ni_faceflux.S
   Face fluxes for an x-sweep finite-volume update:
     step 1: flattening coefficients
     step 2: WENO-Z reconstruction (left/right face values), flattening mix,
             monotonicity check, floors on density/pressure
     step 3: Davis wave-speed HLLC (or HLL if hybrid+shock) Riemann solver
     step 4: artificial viscosity (if cvisc != 0)

   GNU as, AT&T syntax, x86-64 Linux, SysV ABI. SSE2/AVX/AVX2 only (no AVX-512).
   No function calls. All sizes runtime values.
*/

        .text
        .globl  ni_faceflux
        .type   ni_faceflux, @function

/* ---- stack frame offsets (relative to %rsp) ---- */
        .set    O_N, 0
        .set    O_Q, 8
        .set    O_SHOCK, 16
        .set    O_HYBR, 24
        .set    O_TINY, 32
        .set    O_SDENS, 40
        .set    O_SPRES, 48
        .set    O_CVISC, 56
        .set    O_FLUX, 64
        .set    O_COEF, 72          /* flattening coefficient (scratch)   */
        .set    O_UL, 80            /* conserved vector, left state       */
        .set    O_UR, 120           /* conserved vector, right state      */
        .set    O_FL, 160           /* physical flux, left state          */
        .set    O_FR, 200           /* physical flux, right state         */
        .set    O_BUFA, 240         /* 14 doubles: face values of a cell  */
        .set    O_BUFB, 352         /*   (7 left-face + 7 right-face)     */
        .set    FRAME, 464

/* ------------------------------------------------------------------ */
/* WENO_VAR v, floor                                                   */
/*   One variable's reconstruction for cell c: smoothness measures,    */
/*   WENO-Z coefficients, left/right face values, flattening mix,      */
/*   monotonicity check, floor clamps, store into dest buffer.         */
/*   in : %rdi = base of cell c, %r9 = dest buffer,                    */
/*        O_COEF(%rsp) = flattening coefficient, %xmm12 = 0.0,         */
/*        %xmm0..4 free.                                               */
/*   out: var v left value at 8*v(%r9), right value at 8*v+56(%r9).    */
/* ------------------------------------------------------------------ */
.macro WENO_VAR v, floor
        vmovsd      \v*8-112(%rdi), %xmm0       /* s0 */
        vmovsd      \v*8-56(%rdi), %xmm1        /* s1 */
        vmovsd      \v*8(%rdi), %xmm2           /* s2 */
        vmovsd      \v*8+56(%rdi), %xmm3        /* s3 */
        vmovsd      \v*8+112(%rdi), %xmm4       /* s4 */

        /* b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 */
        vaddsd      %xmm1, %xmm1, %xmm8         /* 2s1 */
        vsubsd      %xmm8, %xmm0, %xmm8
        vaddsd      %xmm2, %xmm8, %xmm8         /* (s0-2s1+s2)  */
        vmulsd      %xmm8, %xmm8, %xmm9
        vmulsd      .Lc13_12(%rip), %xmm9, %xmm9
        vaddsd      %xmm1, %xmm1, %xmm10
        vaddsd      %xmm10, %xmm10, %xmm10      /* 4s1 */
        vsubsd      %xmm10, %xmm0, %xmm10       /* s0-4s1 */
        vaddsd      %xmm2, %xmm2, %xmm11
        vaddsd      %xmm11, %xmm2, %xmm11       /* 3s2 */
        vaddsd      %xmm11, %xmm10, %xmm10      /* (s0-4s1+3s2) */
        vmulsd      %xmm10, %xmm10, %xmm10
        vmulsd      .Lc0p25(%rip), %xmm10, %xmm10
        vaddsd      %xmm10, %xmm9, %xmm5        /* b1 */

        /* b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 */
        vaddsd      %xmm2, %xmm2, %xmm8         /* 2s2 */
        vsubsd      %xmm8, %xmm1, %xmm8
        vaddsd      %xmm3, %xmm8, %xmm8         /* (s1-2s2+s3) */
        vmulsd      %xmm8, %xmm8, %xmm9
        vmulsd      .Lc13_12(%rip), %xmm9, %xmm9
        vsubsd      %xmm3, %xmm1, %xmm10        /* (s1-s3) */
        vmulsd      %xmm10, %xmm10, %xmm10
        vmulsd      .Lc0p25(%rip), %xmm10, %xmm10
        vaddsd      %xmm10, %xmm9, %xmm6        /* b2 */

        /* b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 */
        vaddsd      %xmm3, %xmm3, %xmm8         /* 2s3 */
        vsubsd      %xmm8, %xmm2, %xmm8
        vaddsd      %xmm4, %xmm8, %xmm8         /* (s2-2s3+s4) */
        vmulsd      %xmm8, %xmm8, %xmm9
        vmulsd      .Lc13_12(%rip), %xmm9, %xmm9
        vaddsd      %xmm2, %xmm2, %xmm10
        vaddsd      %xmm10, %xmm2, %xmm11       /* 3s2 */
        vaddsd      %xmm3, %xmm3, %xmm10
        vaddsd      %xmm10, %xmm10, %xmm10      /* 4s3 */
        vsubsd      %xmm10, %xmm11, %xmm10      /* 3s2-4s3 */
        vaddsd      %xmm4, %xmm10, %xmm10       /* (3s2-4s3+s4) */
        vmulsd      %xmm10, %xmm10, %xmm10
        vmulsd      .Lc0p25(%rip), %xmm10, %xmm10
        vaddsd      %xmm10, %xmm9, %xmm7        /* b3 */

        /* tau = |b1-b3| ; c_k = 1 + tau/(b_k + 1e-36) */
        vsubsd      %xmm7, %xmm5, %xmm8
        vandpd      .Labs(%rip), %xmm8, %xmm8   /* tau */
        vaddsd      .Lc1e36(%rip), %xmm5, %xmm9
        vdivsd      %xmm9, %xmm8, %xmm9
        vaddsd      .Lone(%rip), %xmm9, %xmm13  /* c1 */
        vaddsd      .Lc1e36(%rip), %xmm6, %xmm9
        vdivsd      %xmm9, %xmm8, %xmm9
        vaddsd      .Lone(%rip), %xmm9, %xmm14  /* c2 */
        vaddsd      .Lc1e36(%rip), %xmm7, %xmm9
        vdivsd      %xmm9, %xmm8, %xmm9
        vaddsd      .Lone(%rip), %xmm9, %xmm15  /* c3 */

        /* weighted sums */
        vxorpd      %xmm5, %xmm5, %xmm5         /* numR */
        vxorpd      %xmm6, %xmm6, %xmm6         /* numL */

        /* X1 = (2s0-7s1+11s2)/6, weight 0.1c1 -> numR */
        vaddsd      %xmm0, %xmm0, %xmm7         /* 2s0 */
        vmulsd      .Lc7(%rip), %xmm1, %xmm8    /* 7s1 */
        vsubsd      %xmm8, %xmm7, %xmm7
        vmulsd      .Lc11(%rip), %xmm2, %xmm8   /* 11s2 */
        vaddsd      %xmm8, %xmm7, %xmm7
        vdivsd      .Lc6(%rip), %xmm7, %xmm7
        vmulsd      .Lc0p1(%rip), %xmm13, %xmm9
        vmulsd      %xmm9, %xmm7, %xmm7
        vaddsd      %xmm7, %xmm5, %xmm5

        /* Y1 = (-s0+5s1+2s2)/6, weight 0.3c1 -> numL */
        vsubsd      %xmm0, %xmm12, %xmm7        /* -s0 */
        vmulsd      .Lc5(%rip), %xmm1, %xmm8    /* 5s1 */
        vaddsd      %xmm8, %xmm7, %xmm7
        vaddsd      %xmm2, %xmm2, %xmm8         /* 2s2 */
        vaddsd      %xmm8, %xmm7, %xmm7
        vdivsd      .Lc6(%rip), %xmm7, %xmm7
        vmulsd      .Lc0p3(%rip), %xmm13, %xmm9
        vmulsd      %xmm9, %xmm7, %xmm7
        vaddsd      %xmm7, %xmm6, %xmm6

        /* X2 = (-s1+5s2+2s3)/6, weight 0.6c2 */
        vsubsd      %xmm1, %xmm12, %xmm7        /* -s1 */
        vmulsd      .Lc5(%rip), %xmm2, %xmm8    /* 5s2 */
        vaddsd      %xmm8, %xmm7, %xmm7
        vaddsd      %xmm3, %xmm3, %xmm8         /* 2s3 */
        vaddsd      %xmm8, %xmm7, %xmm7
        vdivsd      .Lc6(%rip), %xmm7, %xmm7
        vmulsd      .Lc0p6(%rip), %xmm14, %xmm9
        vmulsd      %xmm9, %xmm7, %xmm7
        vaddsd      %xmm7, %xmm5, %xmm5

        /* Y2 = (2s1+5s2-s3)/6, weight 0.6c2 */
        vaddsd      %xmm1, %xmm1, %xmm7         /* 2s1 */
        vmulsd      .Lc5(%rip), %xmm2, %xmm8    /* 5s2 */
        vaddsd      %xmm8, %xmm7, %xmm7
        vsubsd      %xmm3, %xmm7, %xmm7
        vdivsd      .Lc6(%rip), %xmm7, %xmm7
        vmulsd      .Lc0p6(%rip), %xmm14, %xmm9
        vmulsd      %xmm9, %xmm7, %xmm7
        vaddsd      %xmm7, %xmm6, %xmm6

        /* X3 = (2s2+5s3-s4)/6, weight 0.3c3 */
        vaddsd      %xmm2, %xmm2, %xmm7         /* 2s2 */
        vmulsd      .Lc5(%rip), %xmm3, %xmm8    /* 5s3 */
        vaddsd      %xmm8, %xmm7, %xmm7
        vsubsd      %xmm4, %xmm7, %xmm7
        vdivsd      .Lc6(%rip), %xmm7, %xmm7
        vmulsd      .Lc0p3(%rip), %xmm15, %xmm9
        vmulsd      %xmm9, %xmm7, %xmm7
        vaddsd      %xmm7, %xmm5, %xmm5

        /* Y3 = (11s2-7s3+2s4)/6, weight 0.1c3 */
        vmulsd      .Lc11(%rip), %xmm2, %xmm7   /* 11s2 */
        vmulsd      .Lc7(%rip), %xmm3, %xmm8    /* 7s3 */
        vsubsd      %xmm8, %xmm7, %xmm7
        vaddsd      %xmm4, %xmm4, %xmm8         /* 2s4 */
        vaddsd      %xmm8, %xmm7, %xmm7
        vdivsd      .Lc6(%rip), %xmm7, %xmm7
        vmulsd      .Lc0p1(%rip), %xmm15, %xmm9
        vmulsd      %xmm9, %xmm7, %xmm7
        vaddsd      %xmm7, %xmm6, %xmm6

        /* normalise */
        vmulsd      .Lc0p1(%rip), %xmm13, %xmm7
        vmulsd      .Lc0p6(%rip), %xmm14, %xmm8
        vaddsd      %xmm8, %xmm7, %xmm7
        vmulsd      .Lc0p3(%rip), %xmm15, %xmm8
        vaddsd      %xmm8, %xmm7, %xmm7         /* S  */
        vdivsd      %xmm7, %xmm5, %xmm5         /* valR */
        vmulsd      .Lc0p3(%rip), %xmm13, %xmm7
        vmulsd      .Lc0p6(%rip), %xmm14, %xmm8
        vaddsd      %xmm8, %xmm7, %xmm7
        vmulsd      .Lc0p1(%rip), %xmm15, %xmm8
        vaddsd      %xmm8, %xmm7, %xmm7         /* S' */
        vdivsd      %xmm7, %xmm6, %xmm6         /* valL */

        /* flattening mix: value = coef*value + (1-coef)*s2 */
        vmovsd      O_COEF(%rsp), %xmm7
        vmovsd      .Lone(%rip), %xmm8
        vsubsd      %xmm7, %xmm8, %xmm8         /* 1-coef */
        vmulsd      %xmm8, %xmm2, %xmm9         /* (1-coef)*s2 */
        vmulsd      %xmm7, %xmm5, %xmm5
        vaddsd      %xmm9, %xmm5, %xmm5         /* valR */
        vmulsd      %xmm7, %xmm6, %xmm6
        vaddsd      %xmm9, %xmm6, %xmm6         /* valL */

        /* if (valR-s2)*(s2-valL) <= 0 -> both = s2 */
        vsubsd      %xmm2, %xmm5, %xmm7         /* valR-s2 */
        vsubsd      %xmm6, %xmm2, %xmm8         /* s2-valL */
        vmulsd      %xmm8, %xmm7, %xmm7
        vxorpd      %xmm9, %xmm9, %xmm9
        vcomisd     %xmm9, %xmm7
        jbe         70f
        jmp         71f
70:     vmovapd     %xmm2, %xmm5
        vmovapd     %xmm2, %xmm6
71:
        /* floors */
.if \floor == 1
        vmaxsd      O_SDENS(%rsp), %xmm6, %xmm6
        vmaxsd      O_SDENS(%rsp), %xmm5, %xmm5
.endif
.if \floor == 2
        vmaxsd      O_SPRES(%rsp), %xmm6, %xmm6
        vmaxsd      O_SPRES(%rsp), %xmm5, %xmm5
.endif
        vmovsd      %xmm6, \v*8(%r9)            /* left-face value  */
        vmovsd      %xmm5, \v*8+56(%r9)         /* right-face value */
.endm

/* ------------------------------------------------------------------ */
/* RECON: full reconstruction of the cell whose base is in %rdi into   */
/* the buffer pointed to by %r9. Clobbers %rdi-free, all xmm, keeps    */
/* %r9, and leaves %rdi unchanged.                                     */
/* ------------------------------------------------------------------ */
.macro RECON
        vxorpd      %xmm12, %xmm12, %xmm12      /* 0.0 */

        /* flattening coefficient for cell c */
        vmovsd      88(%rdi), %xmm0             /* p(c+1) */
        vsubsd      -24(%rdi), %xmm0, %xmm0     /* - p(c-1) */
        vandpd      .Labs(%rip), %xmm0, %xmm0   /* d */
        vmovsd      144(%rdi), %xmm1            /* p(c+2) */
        vsubsd      -80(%rdi), %xmm1, %xmm1     /* - p(c-2) */
        vandpd      .Labs(%rip), %xmm1, %xmm1
        vmaxsd      .Lc1e99(%rip), %xmm1, %xmm1 /* max(|dp2|,1e-99) */
        vdivsd      %xmm1, %xmm0, %xmm2         /* b  (xmm0 still d) */
        vmovsd      32(%rdi), %xmm3             /* p(c) */
        vmulsd      40(%rdi), %xmm3, %xmm3      /* gamma(c)*p(c) */
        vdivsd      %xmm3, %xmm0, %xmm4         /* z */
        vmovsd      64(%rdi), %xmm5             /* u(c+1) */
        vcomisd     8(%rdi), %xmm5              /* u(c+1) vs u(c) */
        jae         31f                         /* not compression -> 1 */
        vmovsd      .Lc0p85(%rip), %xmm5
        vsubsd      %xmm2, %xmm5, %xmm5         /* 0.85 - b */
        vdivsd      .Lc0p10(%rip), %xmm5, %xmm5 /* /0.10 */
        vmaxsd      .Lzero(%rip), %xmm5, %xmm5
        vminsd      .Lone(%rip), %xmm5, %xmm5   /* clamp to 0..1 */
        vmovsd      .Lc0p75(%rip), %xmm6
        vsubsd      %xmm4, %xmm6, %xmm6         /* 0.75 - z */
        vdivsd      .Lc0p50(%rip), %xmm6, %xmm6 /* /0.50 */
        vminsd      .Lone(%rip), %xmm6, %xmm6   /* cap at 1 */
        vmaxsd      %xmm6, %xmm5, %xmm5         /* larger of the two */
        jmp         32f
31:     vmovsd      .Lone(%rip), %xmm5
32:     vmovsd      %xmm5, O_COEF(%rsp)

        WENO_VAR    0, 1
        WENO_VAR    1, 0
        WENO_VAR    2, 0
        WENO_VAR    3, 0
        WENO_VAR    4, 2
        WENO_VAR    5, 0
        WENO_VAR    6, 0
.endm

/* ------------------------------------------------------------------ */
/* STAR side: star-state flux for the chosen side.                     */
/*   in: xmm10 = S, xmm7 = qs, xmm8 = ps, %r11 = flux output.          */
/* ------------------------------------------------------------------ */
.macro STAR side
.if \side == 0
        vmovsd      64(%r8), %xmm0              /* u */
.else
        vmovsd      8(%r9), %xmm0
.endif
        vsubsd      %xmm0, %xmm10, %xmm1        /* k = S-u */
        vsubsd      %xmm7, %xmm10, %xmm2        /* d = S-qs */
.if \side == 0
        vmovsd      56(%r8), %xmm3              /* rho */
.else
        vmovsd      0(%r9), %xmm3
.endif
        vmulsd      %xmm1, %xmm3, %xmm13        /* rho*k */
        vdivsd      %xmm2, %xmm13, %xmm13       /* star0 = rho*k/d */
        vmulsd      %xmm7, %xmm13, %xmm14       /* star1 = star0*qs */
.if \side == 0
        vmulsd      72(%r8), %xmm3, %xmm4       /* rho*v */
        vmovsd      O_UL+32(%rsp), %xmm9        /* E */
.else
        vmulsd      16(%r9), %xmm3, %xmm4
        vmovsd      O_UR+32(%rsp), %xmm9
.endif
        vmulsd      %xmm1, %xmm4, %xmm4
        vdivsd      %xmm2, %xmm4, %xmm4         /* star2 = rho*v*k/d */
.if \side == 0
        vmulsd      80(%r8), %xmm3, %xmm5       /* rho*w */
.else
        vmulsd      24(%r9), %xmm3, %xmm5
.endif
        vmulsd      %xmm1, %xmm5, %xmm5
        vdivsd      %xmm2, %xmm5, %xmm5         /* star3 = rho*w*k/d */
        vmulsd      %xmm1, %xmm9, %xmm9         /* E*k */
        vmulsd      %xmm7, %xmm8, %xmm15        /* ps*qs */
        vaddsd      %xmm15, %xmm9, %xmm9
.if \side == 0
        vmovsd      88(%r8), %xmm15             /* p */
.else
        vmovsd      32(%r9), %xmm15
.endif
        vmulsd      %xmm0, %xmm15, %xmm15       /* p*u */
        vsubsd      %xmm15, %xmm9, %xmm9
        vdivsd      %xmm2, %xmm9, %xmm9         /* star4 = (E*k+ps*qs-p*u)/d */

.if \side == 0
        /* F = F_side + S*(star - U_side) */
        vsubsd      O_UL+0(%rsp), %xmm13, %xmm13
        vmulsd      %xmm10, %xmm13, %xmm13
        vaddsd      O_FL+0(%rsp), %xmm13, %xmm13
        vmovsd      %xmm13, 0(%r11)
        vsubsd      O_UL+8(%rsp), %xmm14, %xmm14
        vmulsd      %xmm10, %xmm14, %xmm14
        vaddsd      O_FL+8(%rsp), %xmm14, %xmm14
        vmovsd      %xmm14, 8(%r11)
        vsubsd      O_UL+16(%rsp), %xmm4, %xmm4
        vmulsd      %xmm10, %xmm4, %xmm4
        vaddsd      O_FL+16(%rsp), %xmm4, %xmm4
        vmovsd      %xmm4, 16(%r11)
        vsubsd      O_UL+24(%rsp), %xmm5, %xmm5
        vmulsd      %xmm10, %xmm5, %xmm5
        vaddsd      O_FL+24(%rsp), %xmm5, %xmm5
        vmovsd      %xmm5, 24(%r11)
        vsubsd      O_UL+32(%rsp), %xmm9, %xmm9
        vmulsd      %xmm10, %xmm9, %xmm9
        vaddsd      O_FL+32(%rsp), %xmm9, %xmm9
        vmovsd      %xmm9, 32(%r11)
.else
        vsubsd      O_UR+0(%rsp), %xmm13, %xmm13
        vmulsd      %xmm10, %xmm13, %xmm13
        vaddsd      O_FR+0(%rsp), %xmm13, %xmm13
        vmovsd      %xmm13, 0(%r11)
        vsubsd      O_UR+8(%rsp), %xmm14, %xmm14
        vmulsd      %xmm10, %xmm14, %xmm14
        vaddsd      O_FR+8(%rsp), %xmm14, %xmm14
        vmovsd      %xmm14, 8(%r11)
        vsubsd      O_UR+16(%rsp), %xmm4, %xmm4
        vmulsd      %xmm10, %xmm4, %xmm4
        vaddsd      O_FR+16(%rsp), %xmm4, %xmm4
        vmovsd      %xmm4, 16(%r11)
        vsubsd      O_UR+24(%rsp), %xmm5, %xmm5
        vmulsd      %xmm10, %xmm5, %xmm5
        vaddsd      O_FR+24(%rsp), %xmm5, %xmm5
        vmovsd      %xmm5, 24(%r11)
        vsubsd      O_UR+32(%rsp), %xmm9, %xmm9
        vmulsd      %xmm10, %xmm9, %xmm9
        vaddsd      O_FR+32(%rsp), %xmm9, %xmm9
        vmovsd      %xmm9, 32(%r11)
.endif
.endm

/* ------------------------------------------------------------------ */
        .p2align 4
ni_faceflux:
        push        %rbp
        mov         %rsp, %rbp
        sub         $FRAME, %rsp

        /* save arguments */
        mov         %rdi, O_N(%rsp)
        mov         %rsi, O_Q(%rsp)
        mov         %rdx, O_SHOCK(%rsp)
        mov         %rcx, O_HYBR(%rsp)
        vmovsd      %xmm0, O_TINY(%rsp)
        vmovsd      %xmm1, O_SDENS(%rsp)
        vmovsd      %xmm2, O_SPRES(%rsp)
        vmovsd      %xmm3, O_CVISC(%rsp)
        mov         %r8, O_FLUX(%rsp)

        /* reconstruct cell -1 into buffer A */
        mov         O_Q(%rsp), %rdi
        add         $112, %rdi                  /* base of cell -1 */
        lea         O_BUFA(%rsp), %r9
        RECON
        lea         O_BUFA(%rsp), %r8
        lea         O_BUFB(%rsp), %r9
        xor         %r10d, %r10d                /* f = 0 */

.Lface_loop:
        /* rdi = base of cell f = q + 56*(f+3) */
        mov         O_Q(%rsp), %rdi
        imul        $56, %r10, %rax
        lea         168(%rdi,%rax), %rdi
        RECON                                    /* cell f -> buffer at %r9 */

        /* r11 = flux + 40*f */
        mov         O_FLUX(%rsp), %r11
        imul        $40, %r10, %rax
        add         %rax, %r11

        /* ---- load face states ----
           left  state = right-face values of cell f-1 (buffer %r8)
           right state = left-face values of cell f   (buffer %r9) */
        vmovsd      56(%r8), %xmm0              /* rhoL */
        vmovsd      64(%r8), %xmm1              /* uL   */
        vmovsd      72(%r8), %xmm2              /* vL   */
        vmovsd      80(%r8), %xmm3              /* wL   */
        vmovsd      88(%r8), %xmm4              /* pL   */
        vmovsd      96(%r8), %xmm5              /* gammaL */
        vmovsd      104(%r8), %xmm6             /* eintL */
        vmovsd      0(%r9), %xmm7               /* rhoR */
        vmovsd      8(%r9), %xmm8               /* uR   */
        vmovsd      16(%r9), %xmm9              /* vR   */
        vmovsd      24(%r9), %xmm10             /* wR   */
        vmovsd      32(%r9), %xmm11             /* pR   */
        vmovsd      40(%r9), %xmm12             /* gammaR */
        vmovsd      48(%r9), %xmm13             /* eintR */

        /* if min(rhoL,rhoR,pL,pR) < tiny -> flux = 0 (viscosity still added) */
        vminsd      %xmm7, %xmm0, %xmm14
        vminsd      %xmm11, %xmm4, %xmm15
        vminsd      %xmm15, %xmm14, %xmm14
        vcomisd     O_TINY(%rsp), %xmm14
        jb          .Lzeroflux

        /* ---- left conserved vector U and physical flux F ---- */
        vmulsd      %xmm1, %xmm1, %xmm14        /* uL^2 */
        vmulsd      %xmm2, %xmm2, %xmm15        /* vL^2 */
        vaddsd      %xmm15, %xmm14, %xmm14
        vmulsd      %xmm3, %xmm3, %xmm15        /* wL^2 */
        vaddsd      %xmm15, %xmm14, %xmm14      /* sum */
        vmulsd      .Lc0p5(%rip), %xmm0, %xmm15 /* 0.5*rhoL */
        vmulsd      %xmm14, %xmm15, %xmm15
        vaddsd      %xmm6, %xmm15, %xmm15       /* EL */
        vmovsd      %xmm15, O_UL+32(%rsp)
        vmovsd      %xmm0, O_UL+0(%rsp)
        vmulsd      %xmm1, %xmm0, %xmm14        /* rhoL*uL */
        vmovsd      %xmm14, O_UL+8(%rsp)
        vmulsd      %xmm2, %xmm0, %xmm14
        vmovsd      %xmm14, O_UL+16(%rsp)
        vmulsd      %xmm3, %xmm0, %xmm14
        vmovsd      %xmm14, O_UL+24(%rsp)

        vmulsd      %xmm1, %xmm0, %xmm14        /* rhoL*uL */
        vmovsd      %xmm14, O_FL+0(%rsp)        /* FL0 */
        vmulsd      %xmm1, %xmm14, %xmm14       /* rhoL*uL^2 */
        vaddsd      %xmm4, %xmm14, %xmm14       /* + pL */
        vmovsd      %xmm14, O_FL+8(%rsp)        /* FL1 */
        vmovsd      O_UL+16(%rsp), %xmm14
        vmulsd      %xmm1, %xmm14, %xmm14
        vmovsd      %xmm14, O_FL+16(%rsp)       /* FL2 */
        vmovsd      O_UL+24(%rsp), %xmm14
        vmulsd      %xmm1, %xmm14, %xmm14
        vmovsd      %xmm14, O_FL+24(%rsp)       /* FL3 */
        vmovsd      O_UL+32(%rsp), %xmm15       /* EL */
        vaddsd      %xmm4, %xmm15, %xmm15       /* EL+pL */
        vmulsd      %xmm1, %xmm15, %xmm15
        vmovsd      %xmm15, O_FL+32(%rsp)       /* FL4 */

        /* ---- right conserved vector U and physical flux F ---- */
        vmulsd      %xmm8, %xmm8, %xmm14        /* uR^2 */
        vmulsd      %xmm9, %xmm9, %xmm15        /* vR^2 */
        vaddsd      %xmm15, %xmm14, %xmm14
        vmulsd      %xmm10, %xmm10, %xmm15      /* wR^2 */
        vaddsd      %xmm15, %xmm14, %xmm14      /* sum */
        vmulsd      .Lc0p5(%rip), %xmm7, %xmm15 /* 0.5*rhoR */
        vmulsd      %xmm14, %xmm15, %xmm15
        vaddsd      %xmm13, %xmm15, %xmm15      /* ER */
        vmovsd      %xmm15, O_UR+32(%rsp)
        vmovsd      %xmm7, O_UR+0(%rsp)
        vmulsd      %xmm8, %xmm7, %xmm14        /* rhoR*uR */
        vmovsd      %xmm14, O_UR+8(%rsp)
        vmulsd      %xmm9, %xmm7, %xmm14
        vmovsd      %xmm14, O_UR+16(%rsp)
        vmulsd      %xmm10, %xmm7, %xmm14
        vmovsd      %xmm14, O_UR+24(%rsp)

        vmulsd      %xmm8, %xmm7, %xmm14        /* rhoR*uR */
        vmovsd      %xmm14, O_FR+0(%rsp)        /* FR0 */
        vmulsd      %xmm8, %xmm14, %xmm14       /* rhoR*uR^2 */
        vaddsd      %xmm11, %xmm14, %xmm14      /* + pR */
        vmovsd      %xmm14, O_FR+8(%rsp)        /* FR1 */
        vmovsd      O_UR+16(%rsp), %xmm14
        vmulsd      %xmm8, %xmm14, %xmm14
        vmovsd      %xmm14, O_FR+16(%rsp)       /* FR2 */
        vmovsd      O_UR+24(%rsp), %xmm14
        vmulsd      %xmm8, %xmm14, %xmm14
        vmovsd      %xmm14, O_FR+24(%rsp)       /* FR3 */
        vmovsd      O_UR+32(%rsp), %xmm15       /* ER */
        vaddsd      %xmm11, %xmm15, %xmm15      /* ER+pR */
        vmulsd      %xmm8, %xmm15, %xmm15
        vmovsd      %xmm15, O_FR+32(%rsp)       /* FR4 */

        /* ---- Davis wave speeds ----
           cL = sqrt(gammaL*pL/rhoL), cR = sqrt(gammaR*pR/rhoR)
           SL = min(uL-cL, uR-cR); SR = max(uL+cL, uR+cR) */
        vmulsd      %xmm4, %xmm5, %xmm14        /* gammaL*pL */
        vdivsd      %xmm0, %xmm14, %xmm14
        vsqrtsd     %xmm14, %xmm14, %xmm14      /* cL */
        vmulsd      %xmm11, %xmm12, %xmm15      /* gammaR*pR */
        vdivsd      %xmm7, %xmm15, %xmm15
        vsqrtsd     %xmm15, %xmm15, %xmm15      /* cR */
        vsubsd      %xmm14, %xmm1, %xmm6        /* uL-cL */
        vsubsd      %xmm15, %xmm8, %xmm5        /* uR-cR */
        vminsd      %xmm6, %xmm5, %xmm5         /* SL (xmm5) */
        vaddsd      %xmm14, %xmm1, %xmm6        /* uL+cL */
        vaddsd      %xmm15, %xmm8, %xmm11       /* uR+cR */
        vmaxsd      %xmm11, %xmm6, %xmm12       /* SR (xmm12) */

        /* select HLL (hybrid && shock) or HLLC */
        cmpq        $0, O_HYBR(%rsp)
        jne         .Lshk
.Lhllc_entry:
        vxorpd      %xmm0, %xmm0, %xmm0
        vcomisd     %xmm0, %xmm5                /* SL vs 0 */
        jae         .LuseFL                     /* SL >= 0 -> left flux */
        vcomisd     %xmm0, %xmm12               /* SR vs 0 */
        jb          .LuseFR                     /* SR < 0 -> right flux */

        /* ---- HLLC star ---- */
        vmovsd      0(%r9), %xmm0               /* rhoR */
        vmovsd      8(%r9), %xmm1               /* uR */
        vmovsd      56(%r8), %xmm2              /* rhoL */
        vmovsd      64(%r8), %xmm3              /* uL */
        vsubsd      %xmm3, %xmm5, %xmm4         /* SL-uL */
        vmulsd      %xmm2, %xmm4, %xmm4         /* mL */
        vsubsd      %xmm1, %xmm12, %xmm6        /* SR-uR */
        vmulsd      %xmm0, %xmm6, %xmm6         /* mR */
        vmulsd      %xmm1, %xmm6, %xmm7         /* mR*uR */
        vmulsd      %xmm3, %xmm4, %xmm9         /* mL*uL */
        vsubsd      %xmm9, %xmm7, %xmm7
        vmovsd      88(%r8), %xmm8              /* pL */
        vsubsd      32(%r9), %xmm8, %xmm8       /* pL-pR */
        vaddsd      %xmm8, %xmm7, %xmm7
        vsubsd      %xmm4, %xmm6, %xmm8         /* mR-mL */
        vdivsd      %xmm8, %xmm7, %xmm7         /* qs */
        vsubsd      %xmm3, %xmm7, %xmm8         /* qs-uL */
        vmulsd      %xmm4, %xmm8, %xmm8         /* mL*(qs-uL) */
        vaddsd      88(%r8), %xmm8, %xmm8       /* ps */
        vxorpd      %xmm9, %xmm9, %xmm9
        vcomisd     %xmm9, %xmm7                /* qs vs 0 */
        jae         5f                          /* qs >= 0 -> left */
        vmovapd     %xmm12, %xmm10              /* S = SR */
        STAR        1
        jmp         6f
5:      vmovapd     %xmm5, %xmm10               /* S = SL */
        STAR        0
6:
        jmp         .Lvisc

.Lshk:
        mov         O_SHOCK(%rsp), %rax
        cmpq        $0, (%rax,%r10,8)           /* shock[f] (cell f-1) */
        jne         .Lhll_entry
        cmpq        $0, 8(%rax,%r10,8)          /* shock[f+1] (cell f) */
        jne         .Lhll_entry
        jmp         .Lhllc_entry

.Lhll_entry:
        vxorpd      %xmm0, %xmm0, %xmm0
        vcomisd     %xmm0, %xmm5                /* SL vs 0 */
        ja          .LuseFL                     /* SL > 0 -> left flux */
        vcomisd     %xmm0, %xmm12               /* SR vs 0 */
        jb          .LuseFR                     /* SR < 0 -> right flux */

        /* HLL: F = (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
        vsubsd      %xmm5, %xmm12, %xmm13       /* SR-SL */
        vmulsd      %xmm12, %xmm5, %xmm14       /* SR*SL */

        vmovsd      O_FL+0(%rsp), %xmm15
        vmulsd      %xmm12, %xmm15, %xmm15
        vmovsd      O_FR+0(%rsp), %xmm0
        vmulsd      %xmm5, %xmm0, %xmm0
        vsubsd      %xmm0, %xmm15, %xmm15
        vmovsd      O_UR+0(%rsp), %xmm0
        vsubsd      O_UL+0(%rsp), %xmm0, %xmm0
        vmulsd      %xmm14, %xmm0, %xmm0
        vaddsd      %xmm0, %xmm15, %xmm15
        vdivsd      %xmm13, %xmm15, %xmm15
        vmovsd      %xmm15, 0(%r11)

        vmovsd      O_FL+8(%rsp), %xmm15
        vmulsd      %xmm12, %xmm15, %xmm15
        vmovsd      O_FR+8(%rsp), %xmm0
        vmulsd      %xmm5, %xmm0, %xmm0
        vsubsd      %xmm0, %xmm15, %xmm15
        vmovsd      O_UR+8(%rsp), %xmm0
        vsubsd      O_UL+8(%rsp), %xmm0, %xmm0
        vmulsd      %xmm14, %xmm0, %xmm0
        vaddsd      %xmm0, %xmm15, %xmm15
        vdivsd      %xmm13, %xmm15, %xmm15
        vmovsd      %xmm15, 8(%r11)

        vmovsd      O_FL+16(%rsp), %xmm15
        vmulsd      %xmm12, %xmm15, %xmm15
        vmovsd      O_FR+16(%rsp), %xmm0
        vmulsd      %xmm5, %xmm0, %xmm0
        vsubsd      %xmm0, %xmm15, %xmm15
        vmovsd      O_UR+16(%rsp), %xmm0
        vsubsd      O_UL+16(%rsp), %xmm0, %xmm0
        vmulsd      %xmm14, %xmm0, %xmm0
        vaddsd      %xmm0, %xmm15, %xmm15
        vdivsd      %xmm13, %xmm15, %xmm15
        vmovsd      %xmm15, 16(%r11)

        vmovsd      O_FL+24(%rsp), %xmm15
        vmulsd      %xmm12, %xmm15, %xmm15
        vmovsd      O_FR+24(%rsp), %xmm0
        vmulsd      %xmm5, %xmm0, %xmm0
        vsubsd      %xmm0, %xmm15, %xmm15
        vmovsd      O_UR+24(%rsp), %xmm0
        vsubsd      O_UL+24(%rsp), %xmm0, %xmm0
        vmulsd      %xmm14, %xmm0, %xmm0
        vaddsd      %xmm0, %xmm15, %xmm15
        vdivsd      %xmm13, %xmm15, %xmm15
        vmovsd      %xmm15, 24(%r11)

        vmovsd      O_FL+32(%rsp), %xmm15
        vmulsd      %xmm12, %xmm15, %xmm15
        vmovsd      O_FR+32(%rsp), %xmm0
        vmulsd      %xmm5, %xmm0, %xmm0
        vsubsd      %xmm0, %xmm15, %xmm15
        vmovsd      O_UR+32(%rsp), %xmm0
        vsubsd      O_UL+32(%rsp), %xmm0, %xmm0
        vmulsd      %xmm14, %xmm0, %xmm0
        vaddsd      %xmm0, %xmm15, %xmm15
        vdivsd      %xmm13, %xmm15, %xmm15
        vmovsd      %xmm15, 32(%r11)
        jmp         .Lvisc

.LuseFL:
        vmovsd      O_FL+0(%rsp), %xmm0
        vmovsd      %xmm0, 0(%r11)
        vmovsd      O_FL+8(%rsp), %xmm0
        vmovsd      %xmm0, 8(%r11)
        vmovsd      O_FL+16(%rsp), %xmm0
        vmovsd      %xmm0, 16(%r11)
        vmovsd      O_FL+24(%rsp), %xmm0
        vmovsd      %xmm0, 24(%r11)
        vmovsd      O_FL+32(%rsp), %xmm0
        vmovsd      %xmm0, 32(%r11)
        jmp         .Lvisc

.LuseFR:
        vmovsd      O_FR+0(%rsp), %xmm0
        vmovsd      %xmm0, 0(%r11)
        vmovsd      O_FR+8(%rsp), %xmm0
        vmovsd      %xmm0, 8(%r11)
        vmovsd      O_FR+16(%rsp), %xmm0
        vmovsd      %xmm0, 16(%r11)
        vmovsd      O_FR+24(%rsp), %xmm0
        vmovsd      %xmm0, 24(%r11)
        vmovsd      O_FR+32(%rsp), %xmm0
        vmovsd      %xmm0, 32(%r11)
        jmp         .Lvisc

.Lzeroflux:
        vxorpd      %xmm0, %xmm0, %xmm0
        vmovsd      %xmm0, 0(%r11)
        vmovsd      %xmm0, 8(%r11)
        vmovsd      %xmm0, 16(%r11)
        vmovsd      %xmm0, 24(%r11)
        vmovsd      %xmm0, 32(%r11)

.Lvisc:
        /* viscosity, only if cvisc != 0.
           A = cell f-1 (base %rdi-56), B = cell f (base %rdi) (raw q values) */
        mov         O_CVISC(%rsp), %rax
        test        %rax, %rax
        jz          .Lnextface
        vmovsd      O_CVISC(%rsp), %xmm0        /* cvisc */
        vmovsd      -48(%rdi), %xmm1            /* uA */
        vsubsd      8(%rdi), %xmm1, %xmm1       /* uA - uB */
        vxorpd      %xmm2, %xmm2, %xmm2
        vmaxsd      %xmm2, %xmm1, %xmm1         /* max(uA-uB, 0) */
        vmulsd      %xmm0, %xmm1, %xmm1         /* nu */

        /* comp 0: rhoA - rhoB */
        vmovsd      -56(%rdi), %xmm2
        vsubsd      0(%rdi), %xmm2, %xmm2
        vmulsd      %xmm1, %xmm2, %xmm2
        vaddsd      0(%r11), %xmm2, %xmm2
        vmovsd      %xmm2, 0(%r11)

        /* comp 1: rhoA*uA - rhoB*uB */
        vmovsd      -56(%rdi), %xmm2
        vmulsd      -48(%rdi), %xmm2, %xmm2
        vmovsd      0(%rdi), %xmm3
        vmulsd      8(%rdi), %xmm3, %xmm3
        vsubsd      %xmm3, %xmm2, %xmm2
        vmulsd      %xmm1, %xmm2, %xmm2
        vaddsd      8(%r11), %xmm2, %xmm2
        vmovsd      %xmm2, 8(%r11)

        /* comp 2: rhoA*vA - rhoB*vB */
        vmovsd      -56(%rdi), %xmm2
        vmulsd      -40(%rdi), %xmm2, %xmm2
        vmovsd      0(%rdi), %xmm3
        vmulsd      16(%rdi), %xmm3, %xmm3
        vsubsd      %xmm3, %xmm2, %xmm2
        vmulsd      %xmm1, %xmm2, %xmm2
        vaddsd      16(%r11), %xmm2, %xmm2
        vmovsd      %xmm2, 16(%r11)

        /* comp 3: rhoA*wA - rhoB*wB */
        vmovsd      -56(%rdi), %xmm2
        vmulsd      -32(%rdi), %xmm2, %xmm2
        vmovsd      0(%rdi), %xmm3
        vmulsd      24(%rdi), %xmm3, %xmm3
        vsubsd      %xmm3, %xmm2, %xmm2
        vmulsd      %xmm1, %xmm2, %xmm2
        vaddsd      24(%r11), %xmm2, %xmm2
        vmovsd      %xmm2, 24(%r11)

        /* comp 4: EA - EB, E = rho*(u^2+v^2+w^2)/2 + eint */
        vmovsd      -48(%rdi), %xmm2            /* uA */
        vmulsd      %xmm2, %xmm2, %xmm2
        vmovsd      -40(%rdi), %xmm4            /* vA */
        vmulsd      %xmm4, %xmm4, %xmm4
        vaddsd      %xmm4, %xmm2, %xmm2
        vmovsd      -32(%rdi), %xmm4            /* wA */
        vmulsd      %xmm4, %xmm4, %xmm4
        vaddsd      %xmm4, %xmm2, %xmm2         /* sumA */
        vmovsd      -56(%rdi), %xmm4            /* rhoA */
        vmulsd      %xmm4, %xmm2, %xmm2
        vmulsd      .Lc0p5(%rip), %xmm2, %xmm2
        vaddsd      -8(%rdi), %xmm2, %xmm2      /* EA */
        vmovsd      8(%rdi), %xmm3              /* uB */
        vmulsd      %xmm3, %xmm3, %xmm3
        vmovsd      16(%rdi), %xmm4             /* vB */
        vmulsd      %xmm4, %xmm4, %xmm4
        vaddsd      %xmm4, %xmm3, %xmm3
        vmovsd      24(%rdi), %xmm4             /* wB */
        vmulsd      %xmm4, %xmm4, %xmm4
        vaddsd      %xmm4, %xmm3, %xmm3
        vmovsd      0(%rdi), %xmm4              /* rhoB */
        vmulsd      %xmm4, %xmm3, %xmm3
        vmulsd      .Lc0p5(%rip), %xmm3, %xmm3
        vaddsd      48(%rdi), %xmm3, %xmm3      /* EB */
        vsubsd      %xmm3, %xmm2, %xmm2         /* EA - EB */
        vmulsd      %xmm1, %xmm2, %xmm2
        vaddsd      32(%r11), %xmm2, %xmm2
        vmovsd      %xmm2, 32(%r11)

.Lnextface:
        xchg        %r8, %r9                    /* slide reconstruction buffers */
        inc         %r10
        cmp         O_N(%rsp), %r10
        jle         .Lface_loop

        leave
        ret
        .size       ni_faceflux, .-ni_faceflux

/* ------------------------------------------------------------------ */
        .section    .rodata
        .balign     16
.Labs:      .quad 0x7fffffffffffffff        /* |x| mask (both 8-byte lanes) */
            .quad 0x7fffffffffffffff
.Lc13_12:   .quad 0x3ff1555555555555        /* 13.0/12.0, correctly rounded */
.Lone:      .double 1.0
.Lzero:     .double 0.0
.Lc0p5:     .double 0.5
.Lc0p25:    .double 0.25
.Lc0p1:     .double 0.1
.Lc0p3:     .double 0.3
.Lc0p6:     .double 0.6
.Lc0p10:    .double 0.10
.Lc0p50:    .double 0.50
.Lc0p85:    .double 0.85
.Lc0p75:    .double 0.75
.Lc3:       .double 3.0
.Lc5:       .double 5.0
.Lc6:       .double 6.0
.Lc7:       .double 7.0
.Lc11:      .double 11.0
.Lc1e99:    .double 1e-99
.Lc1e36:    .double 1e-36

        .section    .note.GNU-stack,"",@progbits
