/* ni_faceflux: x86-64 GNU as, AT&T syntax, System V ABI.
 *
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                  double tiny, double smalldens, double smallpres,
 *                  double cvisc, double *flux)
 *
 * Scalar SSE2 implementation. No external calls. Per face f the two
 * neighbouring cells are reconstructed on the fly (flattening + WENO-like
 * reconstruction), then the Riemann solver (HLLC / hybrid HLL-HLLC) is applied,
 * followed by optional artificial viscosity.
 */

        .text
        .globl  ni_faceflux
        .type   ni_faceflux, @function

/* ---- frame layout (byte offsets from %rsp) ---- */
        .equ    TINY_S,   0
        .equ    SMALLD_S, 8
        .equ    SMALLP_S, 16
        .equ    CVISC_S,  24
        .equ    TMP_S,    32        /* TMP[0..13]: R state (0..6), L state (7..13) */
        .equ    BUF_S,    144       /* BUF[0..13]: Lstate (0..6), Rstate (7..13)   */
        .equ    COEF_S,   256
        .equ    OMC_S,    264
        .equ    FIDX_S,   272
        .equ    CELL_S,   280
        .equ    J_S,      288
        .equ    V_S,      296
        .equ    S0_S,     304
        .equ    S1_S,     312
        .equ    S2_S,     320
        .equ    S3_S,     328
        .equ    S4_S,     336
        .equ    B1_S,     344
        .equ    B2_S,     352
        .equ    B3_S,     360
        .equ    W1_S,     368
        .equ    W2_S,     376
        .equ    W3_S,     384
        .equ    RV0_S,    392
        .equ    RV1_S,    400
        .equ    RV2_S,    408
        .equ    LV0_S,    416
        .equ    LV1_S,    424
        .equ    LV2_S,    432
        .equ    RIGHT_S,  440
        .equ    LEFT_S,   448
        .equ    CSL_S,    456
        .equ    CSR_S,    464
        .equ    FL_S,     472       /* 5 slots */
        .equ    FR_S,     512       /* 5 slots */
        .equ    UL_S,     552       /* 5 slots */
        .equ    UR_S,     592       /* 5 slots */
        .equ    SL_S,     632
        .equ    SR_S,     640
        .equ    RES_S,    680       /* 5 slots */
        .equ    ML_S,     720
        .equ    MR_S,     728
        .equ    QS_S,     736
        .equ    PS_S,     744
        .equ    DEN_S,    752
        .equ    SRSL_S,   760
        .equ    NU_S,     768
        .equ    VA_S,     776       /* 5 slots */
        .equ    VB_S,     816       /* 5 slots */
        .equ    FRAME,    872

/* SIDE: physical state of one face state at BUF offset p_base.
 *  computes sound speed -> p_cs(%rsp), conserved energy -> p_ux+32,
 *  conserved vector -> p_ux[0..4], physical flux -> p_fx[0..4].
 */
        .macro SIDE p_base, p_fx, p_ux, p_cs
        movsd   \p_base+40(%rsp), %xmm0          /* gamma */
        mulsd   \p_base+32(%rsp), %xmm0          /* gamma*p */
        divsd   \p_base(%rsp), %xmm0             /* gamma*p/rho */
        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, \p_cs(%rsp)               /* sound speed */
        movsd   \p_base+8(%rsp), %xmm1           /* u */
        mulsd   %xmm1, %xmm1
        movsd   \p_base+16(%rsp), %xmm2          /* v */
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   \p_base+24(%rsp), %xmm2          /* w */
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1                     /* u^2+v^2+w^2 */
        movsd   \p_base(%rsp), %xmm3             /* rho */
        mulsd   C05(%rip), %xmm3                 /* 0.5 rho */
        mulsd   %xmm1, %xmm3
        addsd   \p_base+48(%rsp), %xmm3          /* + e */
        movsd   %xmm3, \p_ux+32(%rsp)            /* E */
        movsd   \p_base(%rsp), %xmm3             /* rho */
        movsd   %xmm3, \p_ux(%rsp)               /* U0 = rho */
        movsd   \p_base+8(%rsp), %xmm4           /* u */
        mulsd   %xmm3, %xmm4
        movsd   %xmm4, \p_ux+8(%rsp)             /* U1 = rho u */
        movsd   \p_base+16(%rsp), %xmm5          /* v */
        mulsd   %xmm3, %xmm5
        movsd   %xmm5, \p_ux+16(%rsp)            /* U2 = rho v */
        movsd   \p_base+24(%rsp), %xmm6          /* w */
        mulsd   %xmm3, %xmm6
        movsd   %xmm6, \p_ux+24(%rsp)            /* U3 = rho w */
        movsd   \p_base+8(%rsp), %xmm0           /* u */
        movsd   %xmm4, \p_fx(%rsp)               /* F0 = rho u */
        movapd  %xmm4, %xmm1
        mulsd   %xmm0, %xmm1                     /* rho u u */
        addsd   \p_base+32(%rsp), %xmm1          /* + p */
        movsd   %xmm1, \p_fx+8(%rsp)             /* F1 */
        movapd  %xmm5, %xmm1
        mulsd   %xmm0, %xmm1                     /* rho v u */
        movsd   %xmm1, \p_fx+16(%rsp)            /* F2 */
        movapd  %xmm6, %xmm1
        mulsd   %xmm0, %xmm1                     /* rho w u */
        movsd   %xmm1, \p_fx+24(%rsp)            /* F3 */
        movsd   \p_ux+32(%rsp), %xmm1            /* E */
        addsd   \p_base+32(%rsp), %xmm1          /* E + p */
        mulsd   %xmm0, %xmm1                     /* (E+p) u */
        movsd   %xmm1, \p_fx+32(%rsp)            /* F4 */
        .endm

/* STAR: HLLC star-state flux for the side at p_base with wave speed p_s.
 *  Result -> RES_S[0..4]. Uses QS_S, PS_S.
 */
        .macro STAR p_base, p_s, p_fx, p_ux
        movsd   \p_s(%rsp), %xmm0
        subsd   \p_base+8(%rsp), %xmm0           /* k = S - u */
        movsd   \p_s(%rsp), %xmm1
        subsd   QS_S(%rsp), %xmm1                /* d = S - qs */
        movsd   \p_base(%rsp), %xmm2
        mulsd   %xmm0, %xmm2
        divsd   %xmm1, %xmm2                     /* sr = rho k / d */
        /* comp 0 */
        movapd  %xmm2, %xmm3
        subsd   \p_ux(%rsp), %xmm3
        mulsd   \p_s(%rsp), %xmm3
        addsd   \p_fx(%rsp), %xmm3
        movsd   %xmm3, RES_S(%rsp)
        /* comp 1 */
        movapd  %xmm2, %xmm3
        mulsd   QS_S(%rsp), %xmm3
        subsd   \p_ux+8(%rsp), %xmm3
        mulsd   \p_s(%rsp), %xmm3
        addsd   \p_fx+8(%rsp), %xmm3
        movsd   %xmm3, RES_S+8(%rsp)
        /* comp 2 */
        movapd  %xmm2, %xmm3
        mulsd   \p_base+16(%rsp), %xmm3
        subsd   \p_ux+16(%rsp), %xmm3
        mulsd   \p_s(%rsp), %xmm3
        addsd   \p_fx+16(%rsp), %xmm3
        movsd   %xmm3, RES_S+16(%rsp)
        /* comp 3 */
        movapd  %xmm2, %xmm3
        mulsd   \p_base+24(%rsp), %xmm3
        subsd   \p_ux+24(%rsp), %xmm3
        mulsd   \p_s(%rsp), %xmm3
        addsd   \p_fx+24(%rsp), %xmm3
        movsd   %xmm3, RES_S+24(%rsp)
        /* comp 4: star energy = (E k + ps qs - p u)/d */
        movsd   \p_ux+32(%rsp), %xmm3            /* E */
        mulsd   %xmm0, %xmm3                     /* E k */
        movsd   PS_S(%rsp), %xmm4
        mulsd   QS_S(%rsp), %xmm4                /* ps qs */
        addsd   %xmm4, %xmm3
        movsd   \p_base+32(%rsp), %xmm4          /* p */
        mulsd   \p_base+8(%rsp), %xmm4           /* p u */
        subsd   %xmm4, %xmm3
        divsd   %xmm1, %xmm3                     /* / d */
        subsd   \p_ux+32(%rsp), %xmm3            /* - E */
        mulsd   \p_s(%rsp), %xmm3
        addsd   \p_fx+32(%rsp), %xmm3
        movsd   %xmm3, RES_S+32(%rsp)
        .endm

/* CONS: conserved vector of the cell at pointer p_ptr -> p_out[0..4]. */
        .macro CONS p_ptr, p_out
        movsd   0(\p_ptr), %xmm0                 /* rho */
        movsd   %xmm0, \p_out(%rsp)
        movsd   8(\p_ptr), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, \p_out+8(%rsp)
        movsd   16(\p_ptr), %xmm2
        mulsd   %xmm0, %xmm2
        movsd   %xmm2, \p_out+16(%rsp)
        movsd   24(\p_ptr), %xmm3
        mulsd   %xmm0, %xmm3
        movsd   %xmm3, \p_out+24(%rsp)
        movsd   8(\p_ptr), %xmm4
        mulsd   %xmm4, %xmm4
        movsd   16(\p_ptr), %xmm5
        mulsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm4
        movsd   24(\p_ptr), %xmm5
        mulsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm4
        mulsd   C05(%rip), %xmm0
        mulsd   %xmm4, %xmm0
        addsd   48(\p_ptr), %xmm0                /* + e */
        movsd   %xmm0, \p_out+32(%rsp)
        .endm

/* ======================================================================== */
ni_faceflux:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $FRAME, %rsp

        movq    %rdi, %r12                       /* n */
        movq    %rsi, %r13                       /* q */
        movq    %rdx, %r14                       /* shock */
        movq    %rcx, %r15                       /* hybrid */
        movq    %r8,  %rbx                       /* flux */
        movsd   %xmm0, TINY_S(%rsp)
        movsd   %xmm1, SMALLD_S(%rsp)
        movsd   %xmm2, SMALLP_S(%rsp)
        movsd   %xmm3, CVISC_S(%rsp)
        movq    $0, FIDX_S(%rsp)

/* -------- loop over faces f = 0..n -------- */
face_loop:
        movq    $0, J_S(%rsp)

/* -------- for j = 0,1: cell c = f-1+j -------- */
cell_loop:
        movq    FIDX_S(%rsp), %rax
        addq    J_S(%rsp), %rax
        subq    $1, %rax
        movq    %rax, CELL_S(%rsp)

        /* r8 = PTR = q + 56*(c+1)  (start of cell c-2) */
        movq    CELL_S(%rsp), %r8
        addq    $1, %r8
        imulq   $56, %r8, %r8
        addq    %r13, %r8

        /* ---- flattening coefficient ---- */
        movsd   200(%r8), %xmm0                  /* P(1) */
        subsd   88(%r8), %xmm0                   /* - P(-1) */
        andpd   ABSMASK(%rip), %xmm0             /* d */
        movsd   256(%r8), %xmm1                  /* P(2) */
        subsd   32(%r8), %xmm1                   /* - P(-2) */
        andpd   ABSMASK(%rip), %xmm1
        maxsd   TINY99(%rip), %xmm1              /* max(|..|, 1e-99) */
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2                     /* b */
        movsd   152(%r8), %xmm3                  /* gamma_c */
        mulsd   144(%r8), %xmm3                  /* gamma * P(0) */
        movapd  %xmm0, %xmm4
        divsd   %xmm3, %xmm4                     /* z */
        movsd   ONE(%rip), %xmm8                 /* default coef = 1 */
        movsd   176(%r8), %xmm5                  /* u(c+1) */
        ucomisd 120(%r8), %xmm5                  /* compare with u(c) */
        jae     .Lcoef_done                      /* not (u(c+1) < u(c)) */
        movsd   C085(%rip), %xmm6
        subsd   %xmm2, %xmm6                     /* 0.85 - b */
        divsd   C010(%rip), %xmm6                /* / 0.10 */
        maxsd   ZERO(%rip), %xmm6
        minsd   ONE(%rip), %xmm6                 /* t1 in [0,1] */
        movsd   C075(%rip), %xmm7
        subsd   %xmm4, %xmm7                     /* 0.75 - z */
        divsd   C050(%rip), %xmm7                /* / 0.50 */
        minsd   ONE(%rip), %xmm7                 /* t2 capped at 1 */
        maxsd   %xmm7, %xmm6
        minsd   ONE(%rip), %xmm6
        movapd  %xmm6, %xmm8
.Lcoef_done:
        movsd   %xmm8, COEF_S(%rsp)
        movsd   ONE(%rip), %xmm9
        subsd   %xmm8, %xmm9
        movsd   %xmm9, OMC_S(%rsp)               /* 1 - coef */

        /* ---- reconstruction for the 7 variables ---- */
        movq    %r8, %r9                         /* r9 = PTR + 8 v */
        movq    $0, V_S(%rsp)
.Lvar_loop:
        movsd   0(%r9), %xmm0
        movsd   %xmm0, S0_S(%rsp)
        movsd   56(%r9), %xmm0
        movsd   %xmm0, S1_S(%rsp)
        movsd   112(%r9), %xmm0
        movsd   %xmm0, S2_S(%rsp)
        movsd   168(%r9), %xmm0
        movsd   %xmm0, S3_S(%rsp)
        movsd   224(%r9), %xmm0
        movsd   %xmm0, S4_S(%rsp)

        /* b1 = 13/12 (s0-2s1+s2)^2 + 1/4 (s0-4s1+3s2)^2 */
        movsd   S1_S(%rsp), %xmm5
        addsd   %xmm5, %xmm5                     /* 2 s1 */
        movsd   S0_S(%rsp), %xmm6
        subsd   %xmm5, %xmm6                     /* s0 - 2 s1 */
        addsd   S2_S(%rsp), %xmm6                /* a1 */
        mulsd   %xmm6, %xmm6
        mulsd   C1312(%rip), %xmm6
        movsd   S1_S(%rsp), %xmm7
        mulsd   C4(%rip), %xmm7                  /* 4 s1 */
        movsd   S0_S(%rsp), %xmm8
        subsd   %xmm7, %xmm8                     /* s0 - 4 s1 */
        movsd   S2_S(%rsp), %xmm9
        mulsd   C3(%rip), %xmm9                  /* 3 s2 */
        addsd   %xmm9, %xmm8                     /* e1 */
        mulsd   %xmm8, %xmm8
        mulsd   C025(%rip), %xmm8
        addsd   %xmm8, %xmm6
        movsd   %xmm6, B1_S(%rsp)

        /* b2 = 13/12 (s1-2s2+s3)^2 + 1/4 (s1-s3)^2 */
        movsd   S2_S(%rsp), %xmm5
        addsd   %xmm5, %xmm5                     /* 2 s2 */
        movsd   S1_S(%rsp), %xmm6
        subsd   %xmm5, %xmm6                     /* s1 - 2 s2 */
        addsd   S3_S(%rsp), %xmm6                /* a2 */
        mulsd   %xmm6, %xmm6
        mulsd   C1312(%rip), %xmm6
        movsd   S1_S(%rsp), %xmm7
        subsd   S3_S(%rsp), %xmm7                /* e2 */
        mulsd   %xmm7, %xmm7
        mulsd   C025(%rip), %xmm7
        addsd   %xmm7, %xmm6
        movsd   %xmm6, B2_S(%rsp)

        /* b3 = 13/12 (s2-2s3+s4)^2 + 1/4 (3s2-4s3+s4)^2 */
        movsd   S3_S(%rsp), %xmm5
        addsd   %xmm5, %xmm5                     /* 2 s3 */
        movsd   S2_S(%rsp), %xmm6
        subsd   %xmm5, %xmm6                     /* s2 - 2 s3 */
        addsd   S4_S(%rsp), %xmm6                /* a3 */
        mulsd   %xmm6, %xmm6
        mulsd   C1312(%rip), %xmm6
        movsd   S2_S(%rsp), %xmm7
        mulsd   C3(%rip), %xmm7                  /* 3 s2 */
        movsd   S3_S(%rsp), %xmm8
        mulsd   C4(%rip), %xmm8                  /* 4 s3 */
        subsd   %xmm8, %xmm7                     /* 3s2 - 4s3 */
        addsd   S4_S(%rsp), %xmm7                /* e3 */
        mulsd   %xmm7, %xmm7
        mulsd   C025(%rip), %xmm7
        addsd   %xmm7, %xmm6
        movsd   %xmm6, B3_S(%rsp)

        /* tau = |b1 - b3| */
        movsd   B1_S(%rsp), %xmm0
        subsd   B3_S(%rsp), %xmm0
        andpd   ABSMASK(%rip), %xmm0

        /* c1 = 1 + tau/(b1+1e-36) */
        movsd   B1_S(%rsp), %xmm1
        addsd   C1E36(%rip), %xmm1
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2
        addsd   ONE(%rip), %xmm2
        movsd   %xmm2, W1_S(%rsp)

        /* c2 */
        movsd   B2_S(%rsp), %xmm1
        addsd   C1E36(%rip), %xmm1
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2
        addsd   ONE(%rip), %xmm2
        movsd   %xmm2, W2_S(%rsp)

        /* c3 */
        movsd   B3_S(%rsp), %xmm1
        addsd   C1E36(%rip), %xmm1
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2
        addsd   ONE(%rip), %xmm2
        movsd   %xmm2, W3_S(%rsp)

        /* right-face candidates rv0, rv1, rv2 */
        movsd   S0_S(%rsp), %xmm0
        addsd   %xmm0, %xmm0                     /* 2 s0 */
        movsd   S1_S(%rsp), %xmm1
        mulsd   C7(%rip), %xmm1
        subsd   %xmm1, %xmm0
        movsd   S2_S(%rsp), %xmm1
        mulsd   C11(%rip), %xmm1
        addsd   %xmm1, %xmm0
        divsd   C6(%rip), %xmm0
        movsd   %xmm0, RV0_S(%rsp)

        movsd   S2_S(%rsp), %xmm0
        mulsd   C5(%rip), %xmm0                  /* 5 s2 */
        subsd   S1_S(%rsp), %xmm0                /* - s1 */
        movsd   S3_S(%rsp), %xmm1
        addsd   %xmm1, %xmm1                     /* 2 s3 */
        addsd   %xmm1, %xmm0
        divsd   C6(%rip), %xmm0
        movsd   %xmm0, RV1_S(%rsp)

        movsd   S2_S(%rsp), %xmm0
        addsd   %xmm0, %xmm0                     /* 2 s2 */
        movsd   S3_S(%rsp), %xmm1
        mulsd   C5(%rip), %xmm1                  /* 5 s3 */
        addsd   %xmm1, %xmm0
        subsd   S4_S(%rsp), %xmm0
        divsd   C6(%rip), %xmm0
        movsd   %xmm0, RV2_S(%rsp)

        /* left-face candidates lv0, lv1, lv2 */
        movsd   S1_S(%rsp), %xmm0
        mulsd   C5(%rip), %xmm0                  /* 5 s1 */
        subsd   S0_S(%rsp), %xmm0                /* - s0 */
        movsd   S2_S(%rsp), %xmm1
        addsd   %xmm1, %xmm1                     /* 2 s2 */
        addsd   %xmm1, %xmm0
        divsd   C6(%rip), %xmm0
        movsd   %xmm0, LV0_S(%rsp)

        movsd   S1_S(%rsp), %xmm0
        addsd   %xmm0, %xmm0                     /* 2 s1 */
        movsd   S2_S(%rsp), %xmm1
        mulsd   C5(%rip), %xmm1                  /* 5 s2 */
        addsd   %xmm1, %xmm0
        subsd   S3_S(%rsp), %xmm0
        divsd   C6(%rip), %xmm0
        movsd   %xmm0, LV1_S(%rsp)

        movsd   S2_S(%rsp), %xmm0
        mulsd   C11(%rip), %xmm0                 /* 11 s2 */
        movsd   S3_S(%rsp), %xmm1
        mulsd   C7(%rip), %xmm1                  /* 7 s3 */
        subsd   %xmm1, %xmm0
        movsd   S4_S(%rsp), %xmm1
        addsd   %xmm1, %xmm1                     /* 2 s4 */
        addsd   %xmm1, %xmm0
        divsd   C6(%rip), %xmm0
        movsd   %xmm0, LV2_S(%rsp)

        /* right = (0.1c1 rv0 + 0.6c2 rv1 + 0.3c3 rv2) / (sum of weights) */
        movsd   W1_S(%rsp), %xmm0
        mulsd   C01(%rip), %xmm0                 /* wR1 */
        movsd   W2_S(%rsp), %xmm1
        mulsd   C06(%rip), %xmm1                 /* wR2 */
        movsd   W3_S(%rsp), %xmm2
        mulsd   C03(%rip), %xmm2                 /* wR3 */
        movapd  %xmm0, %xmm3
        addsd   %xmm1, %xmm3
        addsd   %xmm2, %xmm3                     /* den */
        mulsd   RV0_S(%rsp), %xmm0
        mulsd   RV1_S(%rsp), %xmm1
        mulsd   RV2_S(%rsp), %xmm2
        addsd   %xmm1, %xmm0
        addsd   %xmm2, %xmm0
        divsd   %xmm3, %xmm0
        movsd   %xmm0, RIGHT_S(%rsp)

        /* left = (0.3c1 lv0 + 0.6c2 lv1 + 0.1c3 lv2) / (sum of weights) */
        movsd   W1_S(%rsp), %xmm0
        mulsd   C03(%rip), %xmm0                 /* wL1 */
        movsd   W2_S(%rsp), %xmm1
        mulsd   C06(%rip), %xmm1                 /* wL2 */
        movsd   W3_S(%rsp), %xmm2
        mulsd   C01(%rip), %xmm2                 /* wL3 */
        movapd  %xmm0, %xmm3
        addsd   %xmm1, %xmm3
        addsd   %xmm2, %xmm3                     /* den */
        mulsd   LV0_S(%rsp), %xmm0
        mulsd   LV1_S(%rsp), %xmm1
        mulsd   LV2_S(%rsp), %xmm2
        addsd   %xmm1, %xmm0
        addsd   %xmm2, %xmm0
        divsd   %xmm3, %xmm0
        movsd   %xmm0, LEFT_S(%rsp)

        /* mix with cell value: coef*val + (1-coef)*s2 */
        movsd   COEF_S(%rsp), %xmm2
        movsd   OMC_S(%rsp), %xmm3
        movsd   S2_S(%rsp), %xmm4
        movapd  %xmm4, %xmm5
        mulsd   %xmm3, %xmm5                     /* (1-coef) s2 */
        movsd   RIGHT_S(%rsp), %xmm0
        mulsd   %xmm2, %xmm0
        addsd   %xmm5, %xmm0                     /* R */
        movsd   LEFT_S(%rsp), %xmm1
        mulsd   %xmm2, %xmm1
        addsd   %xmm5, %xmm1                     /* L */

        /* monotonicity: if (R-s2)(s2-L) <= 0 then R = L = s2 */
        movapd  %xmm0, %xmm6
        subsd   %xmm4, %xmm6                     /* R - s2 */
        movapd  %xmm4, %xmm7
        subsd   %xmm1, %xmm7                     /* s2 - L */
        mulsd   %xmm7, %xmm6
        xorpd   %xmm8, %xmm8
        ucomisd %xmm8, %xmm6
        ja      .Lmono_ok
        movapd  %xmm4, %xmm0
        movapd  %xmm4, %xmm1
.Lmono_ok:

        /* floors: density (v=0) >= smalldens, pressure (v=4) >= smallpres */
        movq    V_S(%rsp), %rax
        cmpq    $0, %rax
        je      .Lfl_d
        cmpq    $4, %rax
        je      .Lfl_p
        jmp     .Lfl_none
.Lfl_d:
        movsd   SMALLD_S(%rsp), %xmm8
        jmp     .Lfl_go
.Lfl_p:
        movsd   SMALLP_S(%rsp), %xmm8
.Lfl_go:
        maxsd   %xmm8, %xmm0
        maxsd   %xmm8, %xmm1
.Lfl_none:
        movq    V_S(%rsp), %rax
        movsd   %xmm0, 32(%rsp,%rax,8)           /* TMP[v]     = right */
        movsd   %xmm1, 88(%rsp,%rax,8)           /* TMP[7+v]   = left  */

        addq    $8, %r9
        movq    V_S(%rsp), %rax
        addq    $1, %rax
        movq    %rax, V_S(%rsp)
        cmpq    $7, %rax
        jl      .Lvar_loop

        /* copy: BUF[7j + i] = TMP[7j + i], i = 0..6 */
        movq    J_S(%rsp), %rax
        imulq   $7, %rax, %rax
        xorl    %edx, %edx
.Lcp_loop:
        leaq    (%rax,%rdx), %rcx
        movq    32(%rsp,%rcx,8), %r10
        movq    %r10, 144(%rsp,%rcx,8)
        addq    $1, %rdx
        cmpq    $7, %rdx
        jl      .Lcp_loop

        movq    J_S(%rsp), %rax
        addq    $1, %rax
        movq    %rax, J_S(%rsp)
        cmpq    $2, %rax
        jl      cell_loop

/* ================= Riemann solver at face f ================= */
        /* BUF: L state at 144..190 (rho,u,v,w,p,g,e), R state at 200..246 */

        /* zero flux if min(rhoL, rhoR, pL, pR) < tiny */
        movsd   TINY_S(%rsp), %xmm15
        movsd   144(%rsp), %xmm0
        ucomisd %xmm15, %xmm0
        jb      zero_flux
        movsd   200(%rsp), %xmm0
        ucomisd %xmm15, %xmm0
        jb      zero_flux
        movsd   176(%rsp), %xmm0
        ucomisd %xmm15, %xmm0
        jb      zero_flux
        movsd   232(%rsp), %xmm0
        ucomisd %xmm15, %xmm0
        jb      zero_flux

        SIDE    144, FL_S, UL_S, CSL_S
        SIDE    200, FR_S, UR_S, CSR_S

        /* SL = min(uL - csL, uR - csR) */
        movsd   152(%rsp), %xmm0
        subsd   CSL_S(%rsp), %xmm0
        movsd   208(%rsp), %xmm1
        subsd   CSR_S(%rsp), %xmm1
        minsd   %xmm1, %xmm0
        movsd   %xmm0, SL_S(%rsp)

        /* SR = max(uL + csL, uR + csR) */
        movsd   152(%rsp), %xmm0
        addsd   CSL_S(%rsp), %xmm0
        movsd   208(%rsp), %xmm1
        addsd   CSR_S(%rsp), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, SR_S(%rsp)

        /* hybrid mode only if hybrid != 0 and a shock flag is set on f-1 or f */
        testq   %r15, %r15
        jz      nohyb
        movq    FIDX_S(%rsp), %rax
        movq    (%r14,%rax,8), %rcx              /* shock[f]   -> cell f-1 */
        testq   %rcx, %rcx
        jnz     hyb
        movq    8(%r14,%rax,8), %rcx             /* shock[f+1] -> cell f   */
        testq   %rcx, %rcx
        jnz     hyb

/* ---- non-hybrid (pure HLLC) ---- */
nohyb:
        xorpd   %xmm1, %xmm1
        movsd   SL_S(%rsp), %xmm0
        ucomisd %xmm1, %xmm0
        jae     take_L                           /* SL >= 0 */
        movsd   SR_S(%rsp), %xmm0
        ucomisd %xmm1, %xmm0
        jb      take_R                           /* SR < 0 */

        /* mL = rhoL (SL - uL) */
        movsd   SL_S(%rsp), %xmm0
        subsd   152(%rsp), %xmm0
        mulsd   144(%rsp), %xmm0
        movsd   %xmm0, ML_S(%rsp)
        /* mR = rhoR (SR - uR) */
        movsd   SR_S(%rsp), %xmm1
        subsd   208(%rsp), %xmm1
        mulsd   200(%rsp), %xmm1
        movsd   %xmm1, MR_S(%rsp)
        /* qs = (mR uR - mL uL + pL - pR)/(mR - mL) */
        movsd   MR_S(%rsp), %xmm2
        mulsd   208(%rsp), %xmm2
        movsd   ML_S(%rsp), %xmm3
        mulsd   152(%rsp), %xmm3
        subsd   %xmm3, %xmm2
        addsd   176(%rsp), %xmm2
        subsd   232(%rsp), %xmm2
        movsd   MR_S(%rsp), %xmm4
        subsd   ML_S(%rsp), %xmm4
        divsd   %xmm4, %xmm2
        movsd   %xmm2, QS_S(%rsp)
        /* ps = mL (qs - uL) + pL */
        movapd  %xmm2, %xmm5
        subsd   152(%rsp), %xmm5
        mulsd   ML_S(%rsp), %xmm5
        addsd   176(%rsp), %xmm5
        movsd   %xmm5, PS_S(%rsp)
        /* qs >= 0 -> left side with SL, else right side with SR */
        xorpd   %xmm6, %xmm6
        ucomisd %xmm6, %xmm2
        jae     hllc_L
        STAR    200, SR_S, FR_S, UR_S
        jmp     viscosity
hllc_L:
        STAR    144, SL_S, FL_S, UL_S
        jmp     viscosity

/* ---- hybrid HLL / HLLC ---- */
hyb:
        xorpd   %xmm1, %xmm1
        movsd   SL_S(%rsp), %xmm0
        ucomisd %xmm1, %xmm0
        ja      take_L                           /* SL > 0 */
        movsd   SR_S(%rsp), %xmm0
        ucomisd %xmm1, %xmm0
        jb      take_R                           /* SR < 0 */
        movsd   SR_S(%rsp), %xmm0
        mulsd   SL_S(%rsp), %xmm0
        movsd   %xmm0, SRSL_S(%rsp)              /* SR*SL */
        movsd   SR_S(%rsp), %xmm0
        subsd   SL_S(%rsp), %xmm0
        movsd   %xmm0, DEN_S(%rsp)               /* SR-SL */
        xorl    %ecx, %ecx
.Lhyb_loop:
        movsd   SR_S(%rsp), %xmm0
        mulsd   FL_S(%rsp,%rcx,8), %xmm0         /* SR*FL */
        movsd   SL_S(%rsp), %xmm1
        mulsd   FR_S(%rsp,%rcx,8), %xmm1         /* SL*FR */
        subsd   %xmm1, %xmm0
        movsd   UR_S(%rsp,%rcx,8), %xmm2
        subsd   UL_S(%rsp,%rcx,8), %xmm2         /* UR-UL */
        mulsd   SRSL_S(%rsp), %xmm2              /* SR*SL*(UR-UL) */
        addsd   %xmm2, %xmm0
        divsd   DEN_S(%rsp), %xmm0
        movsd   %xmm0, RES_S(%rsp,%rcx,8)
        addq    $1, %rcx
        cmpq    $5, %rcx
        jl      .Lhyb_loop
        jmp     viscosity

/* ---- copy physical left / right flux to RES ---- */
take_L:
        xorl    %ecx, %ecx
.Ltl_loop:
        movq    FL_S(%rsp,%rcx,8), %rax
        movq    %rax, RES_S(%rsp,%rcx,8)
        addq    $1, %rcx
        cmpq    $5, %rcx
        jl      .Ltl_loop
        jmp     viscosity

take_R:
        xorl    %ecx, %ecx
.Ltr_loop:
        movq    FR_S(%rsp,%rcx,8), %rax
        movq    %rax, RES_S(%rsp,%rcx,8)
        addq    $1, %rcx
        cmpq    $5, %rcx
        jl      .Ltr_loop
        jmp     viscosity

/* ---- zero flux ---- */
zero_flux:
        xorl    %ecx, %ecx
.Lzf_loop:
        movq    $0, RES_S(%rsp,%rcx,8)
        addq    $1, %rcx
        cmpq    $5, %rcx
        jl      .Lzf_loop
        /* fall through */

/* ================= viscosity ================= */
viscosity:
        movsd   CVISC_S(%rsp), %xmm0
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        je      store_flux                       /* cvisc == 0 */

        movq    FIDX_S(%rsp), %rax
        leaq    2(%rax), %rcx                    /* cell f-1 = index f+2 */
        imulq   $56, %rcx, %rcx
        addq    %r13, %rcx                       /* &q[cell f-1] */
        leaq    3(%rax), %rdx                    /* cell f */
        imulq   $56, %rdx, %rdx
        addq    %r13, %rdx                       /* &q[cell f] */

        movsd   8(%rcx), %xmm0                   /* uA */
        subsd   8(%rdx), %xmm0                   /* uA - uB */
        xorpd   %xmm1, %xmm1
        maxsd   %xmm1, %xmm0
        mulsd   CVISC_S(%rsp), %xmm0
        movsd   %xmm0, NU_S(%rsp)                /* nu */

        CONS    %rcx, VA_S
        CONS    %rdx, VB_S

        xorl    %ecx, %ecx
.Lvis_loop:
        movsd   VA_S(%rsp,%rcx,8), %xmm0
        subsd   VB_S(%rsp,%rcx,8), %xmm0
        mulsd   NU_S(%rsp), %xmm0
        addsd   RES_S(%rsp,%rcx,8), %xmm0
        movsd   %xmm0, RES_S(%rsp,%rcx,8)
        addq    $1, %rcx
        cmpq    $5, %rcx
        jl      .Lvis_loop

/* ================= store flux[5f .. 5f+4] ================= */
store_flux:
        movq    FIDX_S(%rsp), %rax
        imulq   $40, %rax, %rax
        addq    %rbx, %rax
        xorl    %ecx, %ecx
.Lst_loop:
        movq    RES_S(%rsp,%rcx,8), %rdx
        movq    %rdx, (%rax,%rcx,8)
        addq    $1, %rcx
        cmpq    $5, %rcx
        jl      .Lst_loop

        movq    FIDX_S(%rsp), %rax
        addq    $1, %rax
        movq    %rax, FIDX_S(%rsp)
        cmpq    %r12, %rax
        jle     face_loop

/* ---- epilogue ---- */
        addq    $FRAME, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   ni_faceflux, .-ni_faceflux

/* ---------------- constants ---------------- */
        .section .rodata
        .p2align 4
ABSMASK:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
ONE:     .double 1.0
ZERO:    .double 0.0
TINY99:  .double 1.0e-99
C1E36:   .double 1.0e-36
C1312:   .double 1.0833333333333333              /* 13/12 */
C025:    .double 0.25
C01:     .double 0.1
C03:     .double 0.3
C06:     .double 0.6
C085:    .double 0.85
C075:    .double 0.75
C010:    .double 0.10
C050:    .double 0.50
C05:     .double 0.5
C3:      .double 3.0
C4:      .double 4.0
C5:      .double 5.0
C6:      .double 6.0
C7:      .double 7.0
C11:     .double 11.0

        .section .note.GNU-stack,"",@progbits
