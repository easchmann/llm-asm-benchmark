/*
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                     double tiny, double smalldens, double smallpres,
 *                     double cvisc, double *flux)
 *
 * x86-64 System V, GNU as, AT&T syntax. Scalar SSE2 only, no calls.
 * Scratch: reconstructed left/right face states, 2 * 7 * (n+2) doubles on the stack.
 */

        .text
        .globl  spark_faceflux
        .type   spark_faceflux, @function

/* ---- frame slot offsets (relative to rbp = base of local frame) ---- */
        .equ F_TINY,   0
        .equ F_SDEN,   8
        .equ F_SPRES, 16
        .equ F_CVISC, 24
        .equ F_RFB,   32
        .equ F_LFB,   40
        .equ F_COEF,  48
        .equ F_HY,    56
        .equ LS_RHO,  64
        .equ LS_U,    72
        .equ LS_V,    80
        .equ LS_W,    88
        .equ LS_P,    96
        .equ LS_E,   104
        .equ LS_C,   112
        .equ RS_RHO, 120
        .equ RS_U,   128
        .equ RS_V,   136
        .equ RS_W,   144
        .equ RS_P,   152
        .equ RS_E,   160
        .equ RS_C,   168
        .equ LU,     176          /* left conserved  U0..U4 */
        .equ LFX,    216          /* left physical flux F0..F4 */
        .equ RU,     256          /* right conserved */
        .equ RFX,    296          /* right physical flux */
        .equ FX,     336          /* chosen face flux before viscosity */
        .equ F_SL,   376
        .equ F_SR,   384
        .equ F_QS,   392
        .equ F_PS,   400
        .equ F_SRSL, 408
        .equ F_DSR,  416
        .equ FRAME,  432

/* ---- macros ---- */

/* Flattening contribution of cell j = c+dj; rdx = record of cell c.
   Result is min-accumulated into xmm7 (FIRST=1 initializes). */
        .macro FLATJ DJ, FIRST
        movsd   (32+56*(\DJ+1))(%rdx), %xmm0
        subsd   (32+56*(\DJ-1))(%rdx), %xmm0
        movsd   K_ZERO(%rip), %xmm1
        subsd   %xmm0, %xmm1
        maxsd   %xmm1, %xmm0                    /* d = |p[j+1]-p[j-1]| */
        movsd   (32+56*(\DJ+2))(%rdx), %xmm1
        subsd   (32+56*(\DJ-2))(%rdx), %xmm1
        movsd   K_ZERO(%rip), %xmm2
        subsd   %xmm1, %xmm2
        maxsd   %xmm2, %xmm1
        maxsd   K_1EM99(%rip), %xmm1            /* D */
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2                    /* beta */
        movsd   (40+56*\DJ)(%rdx), %xmm3
        mulsd   (32+56*\DJ)(%rdx), %xmm3        /* gamma_j * p_j */
        movapd  %xmm0, %xmm4
        divsd   %xmm3, %xmm4                    /* z */
        movsd   (8+56*(\DJ+1))(%rdx), %xmm5
        ucomisd (8+56*(\DJ-1))(%rdx), %xmm5     /* xmm5 ? u[j-1] */
        jae     1f                              /* u[j+1] >= u[j-1] -> 1 */
        movsd   K_C085(%rip), %xmm5
        subsd   %xmm2, %xmm5
        divsd   K_C01(%rip), %xmm5
        maxsd   K_ZERO(%rip), %xmm5
        minsd   K_ONE(%rip), %xmm5
        movsd   K_C075(%rip), %xmm6
        subsd   %xmm4, %xmm6
        divsd   K_HALF(%rip), %xmm6
        minsd   K_ONE(%rip), %xmm6
        maxsd   %xmm6, %xmm5
        jmp     2f
1:      movsd   K_ONE(%rip), %xmm5
2:
        .if \FIRST
        movapd  %xmm5, %xmm7
        .else
        minsd   %xmm5, %xmm7
        .endif
        .endm

/* Density / pressure floors, then derived quantities for one face state.
   BASE = register holding the 7 face-state doubles; OFF = slot base. */
        .macro SIDEL BASE, OFF
        movsd   0(\BASE), %xmm0
        maxsd   F_SDEN(%rbp), %xmm0             /* rho */
        movsd   8(\BASE), %xmm1                 /* u */
        movsd   16(\BASE), %xmm2                /* v */
        movsd   24(\BASE), %xmm3                /* w */
        movsd   32(\BASE), %xmm4
        maxsd   F_SPRES(%rbp), %xmm4            /* p */
        movsd   40(\BASE), %xmm5                /* gamma */
        movsd   48(\BASE), %xmm6                /* internal energy */
        movapd  %xmm1, %xmm7
        mulsd   %xmm1, %xmm7
        movapd  %xmm2, %xmm8
        mulsd   %xmm2, %xmm8
        addsd   %xmm8, %xmm7
        movapd  %xmm3, %xmm8
        mulsd   %xmm3, %xmm8
        addsd   %xmm8, %xmm7
        mulsd   %xmm0, %xmm7
        mulsd   K_HALF(%rip), %xmm7
        addsd   %xmm6, %xmm7                    /* E */
        mulsd   %xmm4, %xmm5
        divsd   %xmm0, %xmm5
        sqrtsd  %xmm5, %xmm5                    /* c */
        movsd   %xmm0, \OFF+0(%rbp)
        movsd   %xmm1, \OFF+8(%rbp)
        movsd   %xmm2, \OFF+16(%rbp)
        movsd   %xmm3, \OFF+24(%rbp)
        movsd   %xmm4, \OFF+32(%rbp)
        movsd   %xmm7, \OFF+40(%rbp)
        movsd   %xmm5, \OFF+48(%rbp)
        .endm

/* Physical flux and conserved vector of a side. */
        .macro PHYS OFF, UO, FO
        movsd   \OFF+0(%rbp), %xmm0             /* rho */
        movsd   \OFF+8(%rbp), %xmm1             /* u */
        movsd   \OFF+16(%rbp), %xmm2            /* v */
        movsd   \OFF+24(%rbp), %xmm3            /* w */
        movsd   \OFF+32(%rbp), %xmm4            /* p */
        movsd   \OFF+40(%rbp), %xmm5            /* E */
        movapd  %xmm0, %xmm6
        mulsd   %xmm1, %xmm6                    /* rho u */
        movapd  %xmm0, %xmm7
        mulsd   %xmm2, %xmm7                    /* rho v */
        movapd  %xmm0, %xmm8
        mulsd   %xmm3, %xmm8                    /* rho w */
        movsd   %xmm0, \UO+0(%rbp)
        movsd   %xmm6, \UO+8(%rbp)
        movsd   %xmm7, \UO+16(%rbp)
        movsd   %xmm8, \UO+24(%rbp)
        movsd   %xmm5, \UO+32(%rbp)
        movsd   %xmm6, \FO+0(%rbp)
        movapd  %xmm6, %xmm9
        mulsd   %xmm1, %xmm9
        addsd   %xmm4, %xmm9
        movsd   %xmm9, \FO+8(%rbp)              /* rho u u + p */
        movapd  %xmm6, %xmm9
        mulsd   %xmm2, %xmm9
        movsd   %xmm9, \FO+16(%rbp)             /* rho u v */
        movapd  %xmm6, %xmm9
        mulsd   %xmm3, %xmm9
        movsd   %xmm9, \FO+24(%rbp)             /* rho u w */
        addsd   %xmm4, %xmm5
        mulsd   %xmm1, %xmm5
        movsd   %xmm5, \FO+32(%rbp)             /* (E+p) u */
        .endm

/* Conserved vector of a cell record at G into a0..a4 (uses xmm6, xmm7). */
        .macro CONS G, a0, a1, a2, a3, a4
        movsd   0(\G), \a0
        movsd   8(\G), \a1
        mulsd   \a0, \a1
        movsd   16(\G), \a2
        mulsd   \a0, \a2
        movsd   24(\G), \a3
        mulsd   \a0, \a3
        movsd   8(\G), %xmm6
        mulsd   %xmm6, %xmm6
        movsd   16(\G), %xmm7
        mulsd   %xmm7, %xmm7
        addsd   %xmm7, %xmm6
        movsd   24(\G), %xmm7
        mulsd   %xmm7, %xmm7
        addsd   %xmm7, %xmm6
        mulsd   \a0, %xmm6
        mulsd   K_HALF(%rip), %xmm6
        addsd   48(\G), %xmm6
        movapd  %xmm6, \a4
        .endm

/* Vacuum/tiny test for one density or pressure at slot OFFS. */
        .macro TCHK OFFS
        movsd   \OFFS(%rbp), %xmm0
        ucomisd K_ZERO(%rip), %xmm0
        jbe     1f
        ucomisd F_TINY(%rbp), %xmm0
        jb      .Lfl_zero
1:
        .endm

/* HLL flux component K. */
        .macro HLLK K
        movsd   F_SR(%rbp), %xmm0
        mulsd   LFX+8*\K(%rbp), %xmm0
        movsd   F_SL(%rbp), %xmm1
        mulsd   RFX+8*\K(%rbp), %xmm1
        subsd   %xmm1, %xmm0
        movsd   RU+8*\K(%rbp), %xmm2
        subsd   LU+8*\K(%rbp), %xmm2
        mulsd   F_SRSL(%rbp), %xmm2
        addsd   %xmm2, %xmm0
        divsd   F_DSR(%rbp), %xmm0
        movsd   %xmm0, FX+8*\K(%rbp)
        .endm

/* Copy physical flux component K from SRC block to FX. */
        .macro COPYK SRC, K
        movsd   \SRC+8*\K(%rbp), %xmm0
        movsd   %xmm0, FX+8*\K(%rbp)
        .endm

/* Star-state flux for the chosen side. ST = state slots, UO = conserved slots,
   FO = physical flux slots, SS = wave-speed slot (S). */
        .macro STAR ST, UO, FO, SS
        movsd   \SS(%rbp), %xmm10               /* S */
        movsd   \ST+8(%rbp), %xmm0              /* u */
        movapd  %xmm10, %xmm1
        subsd   %xmm0, %xmm1                    /* S-u */
        movsd   F_QS(%rbp), %xmm2               /* qs */
        movapd  %xmm10, %xmm3
        subsd   %xmm2, %xmm3                    /* S-qs */
        movapd  %xmm1, %xmm4
        divsd   %xmm3, %xmm4                    /* r */
        movsd   \ST+0(%rbp), %xmm5              /* rho */
        mulsd   %xmm4, %xmm5                    /* us0 = rho r */
        movapd  %xmm5, %xmm6
        mulsd   %xmm2, %xmm6                    /* us1 = rho r qs */
        movapd  %xmm5, %xmm7
        mulsd   \ST+16(%rbp), %xmm7             /* us2 = rho r v */
        movapd  %xmm5, %xmm8
        mulsd   \ST+24(%rbp), %xmm8             /* us3 = rho r w */
        movsd   \ST+40(%rbp), %xmm9             /* E */
        mulsd   %xmm4, %xmm9                    /* E r */
        movsd   F_PS(%rbp), %xmm11
        mulsd   %xmm2, %xmm11                   /* ps qs */
        movsd   \ST+32(%rbp), %xmm12            /* p */
        mulsd   \ST+8(%rbp), %xmm12             /* p u */
        subsd   %xmm12, %xmm11
        divsd   %xmm3, %xmm11                   /* (ps qs - p u)/(S-qs) */
        addsd   %xmm11, %xmm9                   /* us4 */
        movapd  %xmm5, %xmm11
        subsd   \UO+0(%rbp), %xmm11
        mulsd   %xmm10, %xmm11
        addsd   \FO+0(%rbp), %xmm11
        movsd   %xmm11, FX+0(%rbp)
        movapd  %xmm6, %xmm11
        subsd   \UO+8(%rbp), %xmm11
        mulsd   %xmm10, %xmm11
        addsd   \FO+8(%rbp), %xmm11
        movsd   %xmm11, FX+8(%rbp)
        movapd  %xmm7, %xmm11
        subsd   \UO+16(%rbp), %xmm11
        mulsd   %xmm10, %xmm11
        addsd   \FO+16(%rbp), %xmm11
        movsd   %xmm11, FX+16(%rbp)
        movapd  %xmm8, %xmm11
        subsd   \UO+24(%rbp), %xmm11
        mulsd   %xmm10, %xmm11
        addsd   \FO+24(%rbp), %xmm11
        movsd   %xmm11, FX+24(%rbp)
        movapd  %xmm9, %xmm11
        subsd   \UO+32(%rbp), %xmm11
        mulsd   %xmm10, %xmm11
        addsd   \FO+32(%rbp), %xmm11
        movsd   %xmm11, FX+32(%rbp)
        .endm

/* Viscosity term k: flux[5f+k] = FX_k + nu*(A_k - B_k); rax = 5f. */
        .macro VISCK K, A, B
        movapd  \A, %xmm13
        subsd   \B, %xmm13
        mulsd   %xmm0, %xmm13
        addsd   FX+8*\K(%rbp), %xmm13
        movsd   %xmm13, 8*\K(%rbx,%rax,8)
        .endm

/* ---- entry ---- */
spark_faceflux:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $FRAME, %rsp
        movq    %rsp, %rbp

        movq    %r8, %rbx                       /* flux */
        movq    %rsi, %r12                      /* q */
        movq    %rdi, %r13                      /* n */
        movq    %rdx, %r14                      /* shock */
        movq    %rcx, %r15                      /* hybrid */
        movsd   %xmm0, F_TINY(%rbp)
        movsd   %xmm1, F_SDEN(%rbp)
        movsd   %xmm2, F_SPRES(%rbp)
        movsd   %xmm3, F_CVISC(%rbp)

        /* scratch: RF and LF, each 7*(n+2) doubles */
        movq    %r13, %rax
        addq    $2, %rax
        imulq   $112, %rax, %rax
        addq    $15, %rax
        andq    $-16, %rax
        subq    %rax, %rsp
        movq    %rsp, F_RFB(%rbp)
        movq    %r13, %rcx
        addq    $2, %rcx
        imulq   $56, %rcx, %rcx
        leaq    (%rsp,%rcx), %rdx
        movq    %rdx, F_LFB(%rbp)

/* ================= Steps 1 and 2: flattening and reconstruction ================= */
        movq    F_RFB(%rbp), %r8
        movq    F_LFB(%rbp), %r9
        xorl    %r10d, %r10d                    /* ci = c+1, c = -1..n */
.Lrc_cell:
        movq    %r10, %rax
        imulq   $56, %rax, %rax
        leaq    168(%r12,%rax), %rdx            /* record of cell c */

        FLATJ   (-1), 1
        FLATJ   (0), 0
        FLATJ   (1), 0
        movsd   %xmm7, F_COEF(%rbp)

        xorl    %r11d, %r11d                    /* variable index */
.Lrc_var:
        leaq    (%rdx,%r11,8), %rsi             /* cell c, variable v */
        movsd   -112(%rsi), %xmm8               /* s0 */
        movsd   -56(%rsi), %xmm9                /* s1 */
        movsd   0(%rsi), %xmm10                 /* s2 */
        movsd   56(%rsi), %xmm11                /* s3 */
        movsd   112(%rsi), %xmm12               /* s4 */

        /* b1 -> xmm3 */
        movapd  %xmm9, %xmm4
        mulsd   K_C2(%rip), %xmm4
        movapd  %xmm8, %xmm3
        subsd   %xmm4, %xmm3
        addsd   %xmm10, %xmm3
        mulsd   %xmm3, %xmm3
        mulsd   K_C1312(%rip), %xmm3
        movapd  %xmm9, %xmm4
        mulsd   K_C4(%rip), %xmm4
        movapd  %xmm8, %xmm5
        subsd   %xmm4, %xmm5
        movapd  %xmm10, %xmm4
        mulsd   K_C3(%rip), %xmm4
        addsd   %xmm4, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   K_C14(%rip), %xmm5
        addsd   %xmm5, %xmm3

        /* b2 -> xmm1 */
        movapd  %xmm10, %xmm4
        mulsd   K_C2(%rip), %xmm4
        movapd  %xmm9, %xmm1
        subsd   %xmm4, %xmm1
        addsd   %xmm11, %xmm1
        mulsd   %xmm1, %xmm1
        mulsd   K_C1312(%rip), %xmm1
        movapd  %xmm9, %xmm5
        subsd   %xmm11, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   K_C14(%rip), %xmm5
        addsd   %xmm5, %xmm1

        /* b3 -> xmm2 */
        movapd  %xmm11, %xmm4
        mulsd   K_C2(%rip), %xmm4
        movapd  %xmm10, %xmm2
        subsd   %xmm4, %xmm2
        addsd   %xmm12, %xmm2
        mulsd   %xmm2, %xmm2
        mulsd   K_C1312(%rip), %xmm2
        movapd  %xmm10, %xmm5
        mulsd   K_C3(%rip), %xmm5
        movapd  %xmm11, %xmm4
        mulsd   K_C4(%rip), %xmm4
        subsd   %xmm4, %xmm5
        addsd   %xmm12, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   K_C14(%rip), %xmm5
        addsd   %xmm5, %xmm2

        /* tau = |b1 - b3| -> xmm6 */
        movapd  %xmm3, %xmm6
        subsd   %xmm2, %xmm6
        movapd  %xmm2, %xmm4
        subsd   %xmm3, %xmm4
        maxsd   %xmm4, %xmm6

        /* c1 -> xmm13, c2 -> xmm14, c3 -> xmm0 */
        movapd  %xmm3, %xmm4
        addsd   K_1EM36(%rip), %xmm4
        movapd  %xmm6, %xmm13
        divsd   %xmm4, %xmm13
        addsd   K_ONE(%rip), %xmm13
        movapd  %xmm1, %xmm4
        addsd   K_1EM36(%rip), %xmm4
        movapd  %xmm6, %xmm14
        divsd   %xmm4, %xmm14
        addsd   K_ONE(%rip), %xmm14
        movapd  %xmm2, %xmm4
        addsd   K_1EM36(%rip), %xmm4
        movapd  %xmm6, %xmm0
        divsd   %xmm4, %xmm0
        addsd   K_ONE(%rip), %xmm0

        /* right-face value -> xmm15 */
        movapd  %xmm13, %xmm1
        mulsd   K_C01(%rip), %xmm1              /* w1 */
        movapd  %xmm14, %xmm2
        mulsd   K_C06(%rip), %xmm2              /* w2 */
        movapd  %xmm0, %xmm3
        mulsd   K_C03(%rip), %xmm3              /* w3 */
        movapd  %xmm1, %xmm4
        addsd   %xmm2, %xmm4
        addsd   %xmm3, %xmm4                    /* sum w */
        movapd  %xmm8, %xmm5                    /* P1 = 2s0 - 7s1 + 11s2 */
        mulsd   K_C2(%rip), %xmm5
        movapd  %xmm9, %xmm6
        mulsd   K_C7(%rip), %xmm6
        subsd   %xmm6, %xmm5
        movapd  %xmm10, %xmm6
        mulsd   K_C11(%rip), %xmm6
        addsd   %xmm6, %xmm5
        mulsd   %xmm1, %xmm5
        movapd  %xmm10, %xmm6                   /* P2 = -s1 + 5s2 + 2s3 */
        mulsd   K_C5(%rip), %xmm6
        movapd  %xmm11, %xmm7
        mulsd   K_C2(%rip), %xmm7
        addsd   %xmm7, %xmm6
        subsd   %xmm9, %xmm6
        mulsd   %xmm2, %xmm6
        addsd   %xmm6, %xmm5
        movapd  %xmm11, %xmm6                   /* P3 = 2s2 + 5s3 - s4 */
        mulsd   K_C5(%rip), %xmm6
        movapd  %xmm10, %xmm7
        mulsd   K_C2(%rip), %xmm7
        addsd   %xmm7, %xmm6
        subsd   %xmm12, %xmm6
        mulsd   %xmm3, %xmm6
        addsd   %xmm6, %xmm5
        divsd   %xmm4, %xmm5
        divsd   K_C6(%rip), %xmm5
        movapd  %xmm5, %xmm15

        /* left-face value -> xmm5 */
        movapd  %xmm13, %xmm1
        mulsd   K_C03(%rip), %xmm1              /* w1 */
        movapd  %xmm14, %xmm2
        mulsd   K_C06(%rip), %xmm2              /* w2 */
        movapd  %xmm0, %xmm3
        mulsd   K_C01(%rip), %xmm3              /* w3 */
        movapd  %xmm1, %xmm4
        addsd   %xmm2, %xmm4
        addsd   %xmm3, %xmm4                    /* sum w */
        movapd  %xmm9, %xmm5                    /* Q1 = -s0 + 5s1 + 2s2 */
        mulsd   K_C5(%rip), %xmm5
        movapd  %xmm10, %xmm6
        mulsd   K_C2(%rip), %xmm6
        addsd   %xmm6, %xmm5
        subsd   %xmm8, %xmm5
        mulsd   %xmm1, %xmm5
        movapd  %xmm9, %xmm6                    /* Q2 = 2s1 + 5s2 - s3 */
        mulsd   K_C2(%rip), %xmm6
        movapd  %xmm10, %xmm7
        mulsd   K_C5(%rip), %xmm7
        addsd   %xmm7, %xmm6
        subsd   %xmm11, %xmm6
        mulsd   %xmm2, %xmm6
        addsd   %xmm6, %xmm5
        movapd  %xmm10, %xmm6                   /* Q3 = 11s2 - 7s3 + 2s4 */
        mulsd   K_C11(%rip), %xmm6
        movapd  %xmm11, %xmm7
        mulsd   K_C7(%rip), %xmm7
        subsd   %xmm7, %xmm6
        movapd  %xmm12, %xmm7
        mulsd   K_C2(%rip), %xmm7
        addsd   %xmm7, %xmm6
        mulsd   %xmm3, %xmm6
        addsd   %xmm6, %xmm5
        divsd   %xmm4, %xmm5
        divsd   K_C6(%rip), %xmm5

        /* mix with cell value: g*value + (1-g)*s2 */
        movsd   F_COEF(%rbp), %xmm6
        movsd   K_ONE(%rip), %xmm4
        subsd   %xmm6, %xmm4                    /* 1-g */
        mulsd   %xmm6, %xmm15
        movapd  %xmm10, %xmm3
        mulsd   %xmm4, %xmm3
        addsd   %xmm3, %xmm15                   /* right R' */
        mulsd   %xmm6, %xmm5
        movapd  %xmm10, %xmm3
        mulsd   %xmm4, %xmm3
        addsd   %xmm3, %xmm5                    /* left L' */

        /* limiter: if (R'-s2)(s2-L') <= 0 then both = s2 */
        movapd  %xmm15, %xmm1
        subsd   %xmm10, %xmm1
        movapd  %xmm10, %xmm2
        subsd   %xmm5, %xmm2
        mulsd   %xmm2, %xmm1
        ucomisd K_ZERO(%rip), %xmm1
        ja      .Lrc_keep
        movapd  %xmm10, %xmm15
        movapd  %xmm10, %xmm5
.Lrc_keep:
        movsd   %xmm15, (%r8,%r11,8)           /* RF[ci][v] */
        movsd   %xmm5, (%r9,%r11,8)            /* LF[ci][v] */

        incq    %r11
        cmpq    $7, %r11
        jb      .Lrc_var

        addq    $56, %r8
        addq    $56, %r9
        incq    %r10
        leaq    2(%r13), %rax
        cmpq    %rax, %r10
        jb      .Lrc_cell

/* ================= Steps 3 and 4: Riemann solve and viscosity ================= */
        movq    F_RFB(%rbp), %r8                /* RF for cell f-1 : ci = f */
        movq    F_LFB(%rbp), %r9
        addq    $56, %r9                        /* LF for cell f   : ci = f+1 */
        xorl    %r10d, %r10d                    /* f */
.Lfl_face:
        /* hybrid flag: hybrid != 0 and (shock[f] or shock[f+1]) */
        xorl    %eax, %eax
        testq   %r15, %r15
        jz      .Lfl_nohy
        cmpq    $0, (%r14,%r10,8)
        jne     .Lfl_hy
        cmpq    $0, 8(%r14,%r10,8)
        je      .Lfl_nohy
.Lfl_hy:
        movl    $1, %eax
.Lfl_nohy:
        movq    %rax, F_HY(%rbp)

        SIDEL   %r8, LS_RHO
        SIDEL   %r9, RS_RHO

        /* S_L, S_R */
        movsd   LS_U(%rbp), %xmm0
        subsd   LS_C(%rbp), %xmm0
        movsd   RS_U(%rbp), %xmm1
        subsd   RS_C(%rbp), %xmm1
        minsd   %xmm1, %xmm0
        movsd   %xmm0, F_SL(%rbp)
        movsd   LS_U(%rbp), %xmm0
        addsd   LS_C(%rbp), %xmm0
        movsd   RS_U(%rbp), %xmm1
        addsd   RS_C(%rbp), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, F_SR(%rbp)

        PHYS    LS_RHO, LU, LFX
        PHYS    RS_RHO, RU, RFX

        /* tiny test: zero flux */
        TCHK    LS_RHO
        TCHK    RS_RHO
        TCHK    LS_P
        TCHK    RS_P

        cmpq    $0, F_HY(%rbp)
        je      .Lfl_hllc

        /* hybrid branch */
        movsd   F_SL(%rbp), %xmm0
        ucomisd K_ZERO(%rip), %xmm0
        ja      .Lfl_useL
        movsd   F_SR(%rbp), %xmm0
        ucomisd K_ZERO(%rip), %xmm0
        jb      .Lfl_useR
        movsd   F_SR(%rbp), %xmm0
        mulsd   F_SL(%rbp), %xmm0
        movsd   %xmm0, F_SRSL(%rbp)
        movsd   F_SR(%rbp), %xmm0
        subsd   F_SL(%rbp), %xmm0
        movsd   %xmm0, F_DSR(%rbp)
        HLLK    0
        HLLK    1
        HLLK    2
        HLLK    3
        HLLK    4
        jmp     .Lfl_visc

        /* HLLC branch */
.Lfl_hllc:
        movsd   F_SL(%rbp), %xmm0
        ucomisd K_ZERO(%rip), %xmm0
        jae     .Lfl_useL                       /* SL >= 0 */

        /* contact speed qs and pressure ps */
        movsd   RS_RHO(%rbp), %xmm0             /* rhoR */
        movsd   RS_U(%rbp), %xmm1               /* uR */
        movsd   F_SR(%rbp), %xmm2
        subsd   %xmm1, %xmm2                    /* SR-uR */
        mulsd   %xmm2, %xmm0                    /* tR = rhoR (SR-uR) */
        movapd  %xmm0, %xmm4
        mulsd   %xmm1, %xmm4                    /* tR uR */
        movsd   LS_RHO(%rbp), %xmm5             /* rhoL */
        movsd   LS_U(%rbp), %xmm6               /* uL */
        movsd   F_SL(%rbp), %xmm7
        subsd   %xmm6, %xmm7                    /* SL-uL */
        mulsd   %xmm7, %xmm5                    /* tL = rhoL (SL-uL) */
        movapd  %xmm5, %xmm8
        mulsd   %xmm6, %xmm8                    /* tL uL */
        subsd   %xmm8, %xmm4
        addsd   LS_P(%rbp), %xmm4
        subsd   RS_P(%rbp), %xmm4               /* numerator */
        movapd  %xmm0, %xmm9
        subsd   %xmm5, %xmm9                    /* denominator */
        divsd   %xmm9, %xmm4                    /* qs */
        movsd   %xmm4, F_QS(%rbp)
        movapd  %xmm4, %xmm10
        subsd   %xmm6, %xmm10                   /* qs-uL */
        mulsd   %xmm10, %xmm5                   /* tL (qs-uL) */
        addsd   LS_P(%rbp), %xmm5               /* ps */
        movsd   %xmm5, F_PS(%rbp)

        movsd   F_QS(%rbp), %xmm0
        ucomisd K_ZERO(%rip), %xmm0
        jae     .Lfl_starL                      /* qs >= 0 */
        movsd   F_SR(%rbp), %xmm0
        ucomisd K_ZERO(%rip), %xmm0
        jae     .Lfl_starR                      /* qs < 0 and SR >= 0 */
        jmp     .Lfl_useR                       /* SR < 0 */

.Lfl_starL:
        STAR    LS_RHO, LU, LFX, F_SL
        jmp     .Lfl_visc
.Lfl_starR:
        STAR    RS_RHO, RU, RFX, F_SR
        jmp     .Lfl_visc

.Lfl_useL:
        COPYK   LFX, 0
        COPYK   LFX, 1
        COPYK   LFX, 2
        COPYK   LFX, 3
        COPYK   LFX, 4
        jmp     .Lfl_visc
.Lfl_useR:
        COPYK   RFX, 0
        COPYK   RFX, 1
        COPYK   RFX, 2
        COPYK   RFX, 3
        COPYK   RFX, 4
        jmp     .Lfl_visc

.Lfl_zero:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, FX+0(%rbp)
        movsd   %xmm0, FX+8(%rbp)
        movsd   %xmm0, FX+16(%rbp)
        movsd   %xmm0, FX+24(%rbp)
        movsd   %xmm0, FX+32(%rbp)

        /* viscosity: cells A = f-1 (rdi), B = f (rsi) */
.Lfl_visc:
        movq    %r10, %rax
        imulq   $56, %rax, %rax
        leaq    168(%r12,%rax), %rdi
        leaq    56(%rdi), %rsi
        movsd   8(%rdi), %xmm0
        subsd   8(%rsi), %xmm0
        maxsd   K_ZERO(%rip), %xmm0
        mulsd   F_CVISC(%rbp), %xmm0            /* nu */
        CONS    %rdi, %xmm1, %xmm2, %xmm3, %xmm4, %xmm5
        CONS    %rsi, %xmm8, %xmm9, %xmm10, %xmm11, %xmm12
        leaq    (%r10,%r10,4), %rax             /* 5f */
        VISCK   0, %xmm1, %xmm8
        VISCK   1, %xmm2, %xmm9
        VISCK   2, %xmm3, %xmm10
        VISCK   3, %xmm4, %xmm11
        VISCK   4, %xmm5, %xmm12

        addq    $56, %r8
        addq    $56, %r9
        incq    %r10
        cmpq    %r13, %r10
        jbe     .Lfl_face

/* ---- epilogue ---- */
        movq    %rbp, %rsp
        addq    $FRAME, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   spark_faceflux, .-spark_faceflux

/* ---- constants ---- */
        .section .rodata
        .p2align 4
K_ZERO:   .double 0.0
K_ONE:    .double 1.0
K_HALF:   .double 0.5
K_C01:    .double 0.1
K_C03:    .double 0.3
K_C06:    .double 0.6
K_C2:     .double 2.0
K_C3:     .double 3.0
K_C4:     .double 4.0
K_C5:     .double 5.0
K_C6:     .double 6.0
K_C7:     .double 7.0
K_C11:    .double 11.0
K_C14:    .double 0.25
K_C085:   .double 0.85
K_C075:   .double 0.75
K_C1312:  .double 1.0833333333333333
K_1EM36:  .double 1e-36
K_1EM99:  .double 1e-99

        .section .note.GNU-stack,"",@progbits
