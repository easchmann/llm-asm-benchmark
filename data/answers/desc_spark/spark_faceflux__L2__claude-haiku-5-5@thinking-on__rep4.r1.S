/*
 * spark_faceflux : x86-64 SysV, GNU as (AT&T syntax)
 *
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                     double tiny, double smalldens, double smallpres,
 *                     double cvisc, double *flux);
 *
 * Register use:
 *   r12 = q + 224 (address of cell 0; cell i at r12 + 56*i)
 *   r13 = shock, r14 = flux, r15 = n, rbx = face index f
 * Frame slots are addressed relative to rbp (see the .equ-style comments).
 */

    .text
    .globl spark_faceflux
    .type  spark_faceflux, @function

/* ------------------------------------------------------------------ */
/* Constants                                                           */
/* ------------------------------------------------------------------ */
    .section .rodata
    .p2align 4
ABSMASK:    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .p2align 3
K_ETA:      .double 1e-99
K_085:      .double 0.85
K_075:      .double 0.75
K_HALF:     .double 0.5
K_ONE:      .double 1.0
K_ZERO:     .double 0.0
K_THIRD:    .double 0.33333333333333333333
K_SEVSIX:   .double 1.16666666666666666667
K_ELEVSIX:  .double 1.83333333333333333333
K_FIVESIX:  .double 0.83333333333333333333
K_SIXTH:    .double 0.16666666666666666667
K_1312:     .double 1.08333333333333333333
K_QUART:    .double 0.25
K_THREE:    .double 3.0
K_FOUR:     .double 4.0
K_01:       .double 0.1
K_06:       .double 0.6
K_03:       .double 0.3
K_EPS36:    .double 1e-36

    .text

/* ------------------------------------------------------------------ */
/* Macros (no calls are made)                                          */
/* ------------------------------------------------------------------ */

/* FTIL O : input rax = j. Computes ftilde_j and stores it at O(%rbp).
   Clobbers rcx, xmm0..xmm7. */
    .macro FTIL O
    imulq $56, %rax, %rcx
    addq  %r12, %rcx
    /* dp = |p_{j+1} - p_{j-1}| */
    movsd 88(%rcx), %xmm2
    subsd -24(%rcx), %xmm2
    andpd ABSMASK(%rip), %xmm2
    /* den = max(eta, |p_{j+2} - p_{j-2}|) */
    movsd 144(%rcx), %xmm1
    subsd -80(%rcx), %xmm1
    andpd ABSMASK(%rip), %xmm1
    maxsd K_ETA(%rip), %xmm1
    /* b = dp / den */
    movapd %xmm2, %xmm0
    divsd %xmm1, %xmm0
    /* Z = dp / (gamma_j * p_j) */
    movsd 40(%rcx), %xmm3
    mulsd 32(%rcx), %xmm3
    movapd %xmm2, %xmm4
    divsd %xmm3, %xmm4
    /* a = max(0, min(1, (0.85 - b)/(0.85-0.75))) */
    movsd K_085(%rip), %xmm5
    subsd %xmm0, %xmm5
    divsd -104(%rbp), %xmm5          /* DA = 0.85 - 0.75 */
    minsd K_ONE(%rip), %xmm5
    maxsd K_ZERO(%rip), %xmm5
    /* t = max(a, min(1, (0.75 - Z)/(0.75-0.25))) */
    movsd K_075(%rip), %xmm6
    subsd %xmm4, %xmm6
    divsd K_HALF(%rip), %xmm6
    minsd K_ONE(%rip), %xmm6
    maxsd %xmm5, %xmm6
    /* if u_{j+1} < u_{j-1} keep t, else 1 */
    movsd 64(%rcx), %xmm7
    ucomisd -48(%rcx), %xmm7
    jb .Lft_keep\@
    movsd K_ONE(%rip), %xmm6
.Lft_keep\@:
    movsd %xmm6, \O(%rbp)
    .endm

/* WVEC X, O : builds W = (rho, rho u, rho v, rho w, E^v) of the cell at
   address X into the 5 doubles at O(%rbp). Clobbers xmm0, xmm1. */
    .macro WVEC X, O
    movsd 0(\X), %xmm0
    movsd %xmm0, \O(%rbp)
    movsd 0(\X), %xmm0
    mulsd 8(\X), %xmm0
    movsd %xmm0, \O+8(%rbp)
    movsd 0(\X), %xmm0
    mulsd 16(\X), %xmm0
    movsd %xmm0, \O+16(%rbp)
    movsd 0(\X), %xmm0
    mulsd 24(\X), %xmm0
    movsd %xmm0, \O+24(%rbp)
    movsd 8(\X), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(\X), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(\X), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 0(\X), %xmm1
    mulsd K_HALF(%rip), %xmm1
    mulsd %xmm0, %xmm1
    addsd 48(\X), %xmm1
    movsd %xmm1, \O+32(%rbp)
    .endm

/* SIDE R,U,V,W,P,G,EE,CS,ES,UA,FA
   Builds for one state: c, E, U-vector (UA[0..4]) and F-vector (FA[0..4]). */
    .macro SIDE R, U, V, W, P, G, EE, CS, ES, UA, FA
    movsd \G(%rbp), %xmm0
    mulsd \P(%rbp), %xmm0
    divsd \R(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, \CS(%rbp)
    /* |u|^2 */
    movsd \U(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd \V(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd \W(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    /* E = 0.5 rho |u|^2 + eps */
    movsd \R(%rbp), %xmm1
    mulsd K_HALF(%rip), %xmm1
    mulsd %xmm0, %xmm1
    addsd \EE(%rbp), %xmm1
    movsd %xmm1, \ES(%rbp)
    /* U vector */
    movsd \R(%rbp), %xmm2
    movsd %xmm2, \UA(%rbp)
    movsd \R(%rbp), %xmm3
    mulsd \U(%rbp), %xmm3              /* rho u */
    movsd %xmm3, \UA+8(%rbp)
    movsd \R(%rbp), %xmm4
    mulsd \V(%rbp), %xmm4
    movsd %xmm4, \UA+16(%rbp)
    movsd \R(%rbp), %xmm4
    mulsd \W(%rbp), %xmm4
    movsd %xmm4, \UA+24(%rbp)
    movsd \ES(%rbp), %xmm4
    movsd %xmm4, \UA+32(%rbp)
    /* F vector */
    movsd %xmm3, \FA(%rbp)             /* rho u */
    movapd %xmm3, %xmm4
    mulsd \U(%rbp), %xmm4              /* rho u u */
    addsd \P(%rbp), %xmm4              /* + p */
    movsd %xmm4, \FA+8(%rbp)
    movapd %xmm3, %xmm4
    mulsd \V(%rbp), %xmm4              /* rho u v */
    movsd %xmm4, \FA+16(%rbp)
    movapd %xmm3, %xmm4
    mulsd \W(%rbp), %xmm4              /* rho u w */
    movsd %xmm4, \FA+24(%rbp)
    movsd \ES(%rbp), %xmm4
    addsd \P(%rbp), %xmm4              /* E + p */
    mulsd \U(%rbp), %xmm4              /* (E+p) u */
    movsd %xmm4, \FA+32(%rbp)
    .endm

/* USTAR R,U,V,W,P,ES,NN,DD,OUT : U*_s (uses q* at -296, p* at -304) */
    .macro USTAR R, U, V, W, P, ES, NN, DD, OUT
    movsd \R(%rbp), %xmm0
    mulsd \NN(%rbp), %xmm0
    divsd \DD(%rbp), %xmm0             /* k = rho N / D */
    movsd %xmm0, \OUT(%rbp)
    movapd %xmm0, %xmm1
    mulsd -296(%rbp), %xmm1            /* k q* */
    movsd %xmm1, \OUT+8(%rbp)
    movsd \R(%rbp), %xmm2
    mulsd \V(%rbp), %xmm2
    mulsd \NN(%rbp), %xmm2
    divsd \DD(%rbp), %xmm2
    movsd %xmm2, \OUT+16(%rbp)
    movsd \R(%rbp), %xmm2
    mulsd \W(%rbp), %xmm2
    mulsd \NN(%rbp), %xmm2
    divsd \DD(%rbp), %xmm2
    movsd %xmm2, \OUT+24(%rbp)
    movsd \ES(%rbp), %xmm3
    mulsd \NN(%rbp), %xmm3
    movsd -304(%rbp), %xmm4
    mulsd -296(%rbp), %xmm4
    addsd %xmm4, %xmm3
    movsd \P(%rbp), %xmm4
    mulsd \U(%rbp), %xmm4
    subsd %xmm4, %xmm3
    divsd \DD(%rbp), %xmm3
    movsd %xmm3, \OUT+32(%rbp)
    .endm

/* ZCHK S : if 0 < S < tiny jump to .LZero */
    .macro ZCHK S
    movsd \S(%rbp), %xmm0
    ucomisd K_ZERO(%rip), %xmm0
    jbe .Lzck_skip\@
    ucomisd -8(%rbp), %xmm0
    jb .LZero
.Lzck_skip\@:
    .endm

/* Flux copies / star formulas, 5 components at offset o */
    .macro CPYFL o
    movsd -392+\o(%rbp), %xmm0
    movsd %xmm0, -552+\o(%rbp)
    .endm

    .macro CPYFR o
    movsd -432+\o(%rbp), %xmm0
    movsd %xmm0, -552+\o(%rbp)
    .endm

    .macro LSTAR o
    movsd -472+\o(%rbp), %xmm0
    subsd -592+\o(%rbp), %xmm0
    mulsd -280(%rbp), %xmm0
    addsd -392+\o(%rbp), %xmm0
    movsd %xmm0, -552+\o(%rbp)
    .endm

    .macro RSTAR o
    movsd -512+\o(%rbp), %xmm0
    subsd -632+\o(%rbp), %xmm0
    mulsd -288(%rbp), %xmm0
    addsd -432+\o(%rbp), %xmm0
    movsd %xmm0, -552+\o(%rbp)
    .endm

/* HLL component (xmm6 must hold SR - SL) */
    .macro HLLV o
    movsd -288(%rbp), %xmm0
    mulsd -392+\o(%rbp), %xmm0         /* SR F_L */
    movsd -280(%rbp), %xmm1
    mulsd -432+\o(%rbp), %xmm1         /* SL F_R */
    subsd %xmm1, %xmm0
    movsd -288(%rbp), %xmm2
    mulsd -280(%rbp), %xmm2            /* SR SL */
    movsd -632+\o(%rbp), %xmm3
    subsd -592+\o(%rbp), %xmm3         /* U_R - U_L */
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm6, %xmm0
    movsd %xmm0, -552+\o(%rbp)
    .endm

/* FVV o : flux[5f+v] = FX[v] + nu (WA[v] - WB[v]); rax = &flux[5f] */
    .macro FVV o
    movsd -672+\o(%rbp), %xmm0
    subsd -712+\o(%rbp), %xmm0
    mulsd -112(%rbp), %xmm0
    addsd -552+\o(%rbp), %xmm0
    movsd %xmm0, \o(%rax)
    .endm

/* ------------------------------------------------------------------ */
/* Entry point                                                         */
/* ------------------------------------------------------------------ */
spark_faceflux:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp
    movq  %rsp, %rbp
    subq  $856, %rsp

    /* Frame slots:
       -8 tiny, -16 smalldens, -24 smallpres, -32 cvisc, -40 hybrid,
       -48 H flag, -56 k, -64 C, -72 fC, -80/-88/-96 ftilde(C-1,C,C+1),
       -104 DA, -112 nu,
       -256 buf0 (Q+ of cell f-1, 7 vars), -200 buf1 (Q- of cell f, 7 vars),
       -264 cL, -272 cR, -280 SL, -288 SR, -296 q*, -304 p*,
       -312 NL, -320 DL, -328 NR, -336 DR, -344 EL, -352 ER,
       -392 FL[5], -432 FR[5], -472 U*L[5], -512 U*R[5], -552 FX[5],
       -592 UL[5], -632 UR[5], -672 WA[5], -712 WB[5],
       -720 beta1, -728 beta2, -736 beta3, -744 tau5, -752/-760/-768 T1..T3,
       -776/-784/-792 omegaP, -800/-808/-816 omegaM, -824 Q+, -832 Q- */

    movsd %xmm0, -8(%rbp)
    movsd %xmm1, -16(%rbp)
    movsd %xmm2, -24(%rbp)
    movsd %xmm3, -32(%rbp)
    movq  %rcx, -40(%rbp)
    leaq  224(%rsi), %r12              /* cell 0 */
    movq  %rdx, %r13                   /* shock */
    movq  %r8, %r14                    /* flux */
    movq  %rdi, %r15                   /* n */

    movsd K_085(%rip), %xmm0
    subsd K_075(%rip), %xmm0
    movsd %xmm0, -104(%rbp)            /* DA = 0.85 - 0.75 */

    xorl  %ebx, %ebx                   /* f = 0 */

.Lface:
    cmpq  %r15, %rbx
    jg    .Ldone

    /* ---------- reconstruction for k = 0 (C = f-1) and k = 1 (C = f) ---------- */
    movq  $0, -56(%rbp)
.Lk:
    leaq  -1(%rbx), %rax
    addq  -56(%rbp), %rax
    movq  %rax, -64(%rbp)              /* C = f - 1 + k */

    /* flattening: fC = min(ft[C-1], ft[C], ft[C+1]) */
    movq  -64(%rbp), %rax
    subq  $1, %rax
    FTIL  -80
    movq  -64(%rbp), %rax
    FTIL  -88
    movq  -64(%rbp), %rax
    addq  $1, %rax
    FTIL  -96
    movsd -80(%rbp), %xmm0
    minsd -88(%rbp), %xmm0
    minsd -96(%rbp), %xmm0
    movsd %xmm0, -72(%rbp)

    /* per variable reconstruction, v in r10 */
    xorl  %r10d, %r10d
.Lv:
    movq  -64(%rbp), %rax
    imulq $56, %rax, %rax
    leaq  (%r12,%rax), %rdx
    leaq  (%rdx,%r10,8), %rdx          /* &q_0 for this variable */
    movsd -112(%rdx), %xmm8            /* a = q_-2 */
    movsd -56(%rdx), %xmm9             /* b = q_-1 */
    movsd 0(%rdx), %xmm10              /* c = q_0  */
    movsd 56(%rdx), %xmm11             /* d = q_1  */
    movsd 112(%rdx), %xmm12            /* e = q_2  */

    /* beta1 */
    movapd %xmm8, %xmm0
    movapd %xmm9, %xmm1
    addsd  %xmm1, %xmm1
    subsd  %xmm1, %xmm0
    addsd  %xmm10, %xmm0
    mulsd  %xmm0, %xmm0
    mulsd  K_1312(%rip), %xmm0
    movapd %xmm8, %xmm1
    movapd %xmm9, %xmm2
    mulsd  K_FOUR(%rip), %xmm2
    subsd  %xmm2, %xmm1
    movapd %xmm10, %xmm2
    mulsd  K_THREE(%rip), %xmm2
    addsd  %xmm2, %xmm1
    mulsd  %xmm1, %xmm1
    mulsd  K_QUART(%rip), %xmm1
    addsd  %xmm1, %xmm0
    movsd  %xmm0, -720(%rbp)

    /* beta2 */
    movapd %xmm9, %xmm0
    movapd %xmm10, %xmm1
    addsd  %xmm1, %xmm1
    subsd  %xmm1, %xmm0
    addsd  %xmm11, %xmm0
    mulsd  %xmm0, %xmm0
    mulsd  K_1312(%rip), %xmm0
    movapd %xmm9, %xmm1
    subsd  %xmm11, %xmm1
    mulsd  %xmm1, %xmm1
    mulsd  K_QUART(%rip), %xmm1
    addsd  %xmm1, %xmm0
    movsd  %xmm0, -728(%rbp)

    /* beta3 */
    movapd %xmm10, %xmm0
    movapd %xmm11, %xmm1
    addsd  %xmm1, %xmm1
    subsd  %xmm1, %xmm0
    addsd  %xmm12, %xmm0
    mulsd  %xmm0, %xmm0
    mulsd  K_1312(%rip), %xmm0
    movapd %xmm10, %xmm1
    mulsd  K_THREE(%rip), %xmm1
    movapd %xmm11, %xmm2
    mulsd  K_FOUR(%rip), %xmm2
    subsd  %xmm2, %xmm1
    addsd  %xmm12, %xmm1
    mulsd  %xmm1, %xmm1
    mulsd  K_QUART(%rip), %xmm1
    addsd  %xmm1, %xmm0
    movsd  %xmm0, -736(%rbp)

    /* tau5 = |beta1 - beta3| */
    movsd  -720(%rbp), %xmm0
    subsd  -736(%rbp), %xmm0
    andpd  ABSMASK(%rip), %xmm0
    movsd  %xmm0, -744(%rbp)

    /* T_k = 1 + tau5 / (beta_k + 1e-36) */
    movsd  -744(%rbp), %xmm0
    movsd  -720(%rbp), %xmm1
    addsd  K_EPS36(%rip), %xmm1
    divsd  %xmm1, %xmm0
    addsd  K_ONE(%rip), %xmm0
    movsd  %xmm0, -752(%rbp)
    movsd  -744(%rbp), %xmm0
    movsd  -728(%rbp), %xmm1
    addsd  K_EPS36(%rip), %xmm1
    divsd  %xmm1, %xmm0
    addsd  K_ONE(%rip), %xmm0
    movsd  %xmm0, -760(%rbp)
    movsd  -744(%rbp), %xmm0
    movsd  -736(%rbp), %xmm1
    addsd  K_EPS36(%rip), %xmm1
    divsd  %xmm1, %xmm0
    addsd  K_ONE(%rip), %xmm0
    movsd  %xmm0, -768(%rbp)

    /* omega+ with g+ = (0.1, 0.6, 0.3) */
    movsd  -752(%rbp), %xmm0
    mulsd  K_01(%rip), %xmm0
    movsd  -760(%rbp), %xmm1
    mulsd  K_06(%rip), %xmm1
    movsd  -768(%rbp), %xmm2
    mulsd  K_03(%rip), %xmm2
    movapd %xmm0, %xmm3
    addsd  %xmm1, %xmm3
    addsd  %xmm2, %xmm3
    divsd  %xmm3, %xmm0
    divsd  %xmm3, %xmm1
    divsd  %xmm3, %xmm2
    movsd  %xmm0, -776(%rbp)
    movsd  %xmm1, -784(%rbp)
    movsd  %xmm2, -792(%rbp)

    /* omega- with g- = (0.3, 0.6, 0.1) */
    movsd  -752(%rbp), %xmm0
    mulsd  K_03(%rip), %xmm0
    movsd  -760(%rbp), %xmm1
    mulsd  K_06(%rip), %xmm1
    movsd  -768(%rbp), %xmm2
    mulsd  K_01(%rip), %xmm2
    movapd %xmm0, %xmm3
    addsd  %xmm1, %xmm3
    addsd  %xmm2, %xmm3
    divsd  %xmm3, %xmm0
    divsd  %xmm3, %xmm1
    divsd  %xmm3, %xmm2
    movsd  %xmm0, -800(%rbp)
    movsd  %xmm1, -808(%rbp)
    movsd  %xmm2, -816(%rbp)

    /* plus-stencil polynomials P1 (xmm4), P2 (xmm5), P3 (xmm6) */
    movapd %xmm8, %xmm4
    mulsd  K_THIRD(%rip), %xmm4
    movapd %xmm9, %xmm7
    mulsd  K_SEVSIX(%rip), %xmm7
    subsd  %xmm7, %xmm4
    movapd %xmm10, %xmm7
    mulsd  K_ELEVSIX(%rip), %xmm7
    addsd  %xmm7, %xmm4

    movapd %xmm10, %xmm5
    mulsd  K_FIVESIX(%rip), %xmm5
    movapd %xmm9, %xmm7
    mulsd  K_SIXTH(%rip), %xmm7
    subsd  %xmm7, %xmm5
    movapd %xmm11, %xmm7
    mulsd  K_THIRD(%rip), %xmm7
    addsd  %xmm7, %xmm5

    movapd %xmm10, %xmm6
    mulsd  K_THIRD(%rip), %xmm6
    movapd %xmm11, %xmm7
    mulsd  K_FIVESIX(%rip), %xmm7
    addsd  %xmm7, %xmm6
    movapd %xmm12, %xmm7
    mulsd  K_SIXTH(%rip), %xmm7
    subsd  %xmm7, %xmm6

    /* minus-stencil polynomials M1 (xmm13), M2 (xmm14), M3 (xmm15) */
    movapd %xmm9, %xmm13
    mulsd  K_FIVESIX(%rip), %xmm13
    movapd %xmm8, %xmm7
    mulsd  K_SIXTH(%rip), %xmm7
    subsd  %xmm7, %xmm13
    movapd %xmm10, %xmm7
    mulsd  K_THIRD(%rip), %xmm7
    addsd  %xmm7, %xmm13

    movapd %xmm9, %xmm14
    mulsd  K_THIRD(%rip), %xmm14
    movapd %xmm10, %xmm7
    mulsd  K_FIVESIX(%rip), %xmm7
    addsd  %xmm7, %xmm14
    movapd %xmm11, %xmm7
    mulsd  K_SIXTH(%rip), %xmm7
    subsd  %xmm7, %xmm14

    movapd %xmm10, %xmm15
    mulsd  K_ELEVSIX(%rip), %xmm15
    movapd %xmm11, %xmm7
    mulsd  K_SEVSIX(%rip), %xmm7
    subsd  %xmm7, %xmm15
    movapd %xmm12, %xmm7
    mulsd  K_THIRD(%rip), %xmm7
    addsd  %xmm7, %xmm15

    /* sums: sP = sum omegaP*P, sM = sum omegaM*M */
    movsd  -776(%rbp), %xmm0
    mulsd  %xmm4, %xmm0
    movsd  -784(%rbp), %xmm1
    mulsd  %xmm5, %xmm1
    addsd  %xmm1, %xmm0
    movsd  -792(%rbp), %xmm1
    mulsd  %xmm6, %xmm1
    addsd  %xmm1, %xmm0
    movsd  -800(%rbp), %xmm2
    mulsd  %xmm13, %xmm2
    movsd  -808(%rbp), %xmm3
    mulsd  %xmm14, %xmm3
    addsd  %xmm3, %xmm2
    movsd  -816(%rbp), %xmm3
    mulsd  %xmm15, %xmm3
    addsd  %xmm3, %xmm2

    /* q+ = fC sP + (1-fC) c ; q- = fC sM + (1-fC) c */
    movsd  -72(%rbp), %xmm1            /* fC */
    mulsd  %xmm1, %xmm0
    mulsd  %xmm1, %xmm2
    movsd  K_ONE(%rip), %xmm3
    subsd  %xmm1, %xmm3                /* 1 - fC */
    movapd %xmm3, %xmm4
    mulsd  %xmm10, %xmm4
    addsd  %xmm4, %xmm0
    movapd %xmm3, %xmm4
    mulsd  %xmm10, %xmm4
    addsd  %xmm4, %xmm2
    movsd  %xmm0, -824(%rbp)           /* q+ */
    movsd  %xmm2, -832(%rbp)           /* q- */

    /* if (q+ - c)(c - q-) <= 0 then both = c */
    movsd  -824(%rbp), %xmm0
    subsd  %xmm10, %xmm0
    movsd  %xmm10, %xmm1
    subsd  -832(%rbp), %xmm1
    mulsd  %xmm1, %xmm0
    ucomisd K_ZERO(%rip), %xmm0
    jp     .Lnorep
    ja     .Lnorep
    movsd  %xmm10, -824(%rbp)
    movsd  %xmm10, -832(%rbp)
.Lnorep:

    /* store: k=0 -> Q+ into buf0, k=1 -> Q- into buf1 */
    movq   -56(%rbp), %rdi
    imulq  $56, %rdi, %rdi
    leaq   (%rdi,%r10,8), %rdi
    cmpq   $0, -56(%rbp)
    jne    .Lsel_m
    movsd  -824(%rbp), %xmm0
    jmp    .Lsel_done
.Lsel_m:
    movsd  -832(%rbp), %xmm0
.Lsel_done:
    movsd  %xmm0, -256(%rbp,%rdi,1)

    incq   %r10
    cmpq   $7, %r10
    jb     .Lv

    incq   -56(%rbp)
    cmpq   $2, -56(%rbp)
    jb     .Lk

    /* ---------- face states: clamp densities and pressures ---------- */
    movsd  -256(%rbp), %xmm0
    maxsd  -16(%rbp), %xmm0
    movsd  %xmm0, -256(%rbp)
    movsd  -224(%rbp), %xmm0
    maxsd  -24(%rbp), %xmm0
    movsd  %xmm0, -224(%rbp)
    movsd  -200(%rbp), %xmm0
    maxsd  -16(%rbp), %xmm0
    movsd  %xmm0, -200(%rbp)
    movsd  -168(%rbp), %xmm0
    maxsd  -24(%rbp), %xmm0
    movsd  %xmm0, -168(%rbp)

    /* shock flag H = shock[f] || shock[f+1]  (both registers cleared first) */
    xorl   %eax, %eax
    xorl   %ecx, %ecx
    cmpq   $0, (%r13,%rbx,8)
    setne  %al
    cmpq   $0, 8(%r13,%rbx,8)
    setne  %cl
    orl    %ecx, %eax
    movq   %rax, -48(%rbp)

    /* zero Riemann flux if 0 < rho < tiny or 0 < p < tiny on either side */
    ZCHK   -256
    ZCHK   -224
    ZCHK   -200
    ZCHK   -168

    /* ---------- Riemann solve ---------- */
    SIDE   -256, -248, -240, -232, -224, -216, -208, -264, -344, -592, -392
    SIDE   -200, -192, -184, -176, -168, -160, -152, -272, -352, -632, -432

    /* S_L = min(uL - cL, uR - cR) ; S_R = max(uL + cL, uR + cR) */
    movsd  -248(%rbp), %xmm0
    subsd  -264(%rbp), %xmm0
    movsd  -192(%rbp), %xmm1
    subsd  -272(%rbp), %xmm1
    minsd  %xmm1, %xmm0
    movsd  %xmm0, -280(%rbp)
    movsd  -248(%rbp), %xmm0
    addsd  -264(%rbp), %xmm0
    movsd  -192(%rbp), %xmm1
    addsd  -272(%rbp), %xmm1
    maxsd  %xmm1, %xmm0
    movsd  %xmm0, -288(%rbp)

    /* NR = SR - uR ; NL = SL - uL */
    movsd  -288(%rbp), %xmm0
    subsd  -192(%rbp), %xmm0
    movsd  %xmm0, -328(%rbp)
    movsd  -280(%rbp), %xmm1
    subsd  -248(%rbp), %xmm1
    movsd  %xmm1, -312(%rbp)

    /* q* = (rhoR uR NR - rhoL uL NL + pL - pR) / (rhoR NR - rhoL NL) */
    movsd  -200(%rbp), %xmm2
    mulsd  -192(%rbp), %xmm2
    mulsd  %xmm0, %xmm2
    movsd  -256(%rbp), %xmm3
    mulsd  -248(%rbp), %xmm3
    mulsd  %xmm1, %xmm3
    subsd  %xmm3, %xmm2
    addsd  -224(%rbp), %xmm2
    subsd  -168(%rbp), %xmm2
    movsd  -200(%rbp), %xmm4
    mulsd  %xmm0, %xmm4
    movsd  -256(%rbp), %xmm5
    mulsd  %xmm1, %xmm5
    subsd  %xmm5, %xmm4
    divsd  %xmm4, %xmm2
    movsd  %xmm2, -296(%rbp)

    /* D_L = SL - q* ; D_R = SR - q* */
    movsd  -280(%rbp), %xmm0
    subsd  -296(%rbp), %xmm0
    movsd  %xmm0, -320(%rbp)
    movsd  -288(%rbp), %xmm0
    subsd  -296(%rbp), %xmm0
    movsd  %xmm0, -336(%rbp)

    /* p* = rhoL NL (q* - uL) + pL */
    movsd  -256(%rbp), %xmm0
    mulsd  -312(%rbp), %xmm0
    movsd  -296(%rbp), %xmm1
    subsd  -248(%rbp), %xmm1
    mulsd  %xmm1, %xmm0
    addsd  -224(%rbp), %xmm0
    movsd  %xmm0, -304(%rbp)

    /* U*_L and U*_R */
    USTAR  -256, -248, -240, -232, -224, -344, -312, -320, -472
    USTAR  -200, -192, -184, -176, -168, -352, -328, -336, -512

    /* ---------- flux selection ---------- */
    cmpq   $0, -40(%rbp)
    je     .Lnorm
    cmpq   $0, -48(%rbp)
    je     .Lnorm
    /* hybrid path with shock */
    movsd  -280(%rbp), %xmm0
    ucomisd K_ZERO(%rip), %xmm0
    ja     .LcopyFL
    movsd  -288(%rbp), %xmm0
    ucomisd K_ZERO(%rip), %xmm0
    jb     .LcopyFR
    /* HLL: needs SR - SL in xmm6 */
    movsd  -288(%rbp), %xmm6
    subsd  -280(%rbp), %xmm6
    jmp    .LHLL

.Lnorm:
    movsd  -280(%rbp), %xmm0
    ucomisd K_ZERO(%rip), %xmm0
    jae    .LcopyFL                    /* S_L >= 0 */
    movsd  -296(%rbp), %xmm0
    ucomisd K_ZERO(%rip), %xmm0
    jae    .LLstar                     /* S_L < 0, q* >= 0 */
    movsd  -288(%rbp), %xmm0
    ucomisd K_ZERO(%rip), %xmm0
    jae    .LRstar                     /* S_L < 0, q* < 0, S_R >= 0 */
    jmp    .LcopyFR

.LcopyFL:
    CPYFL  0
    CPYFL  8
    CPYFL  16
    CPYFL  24
    CPYFL  32
    jmp    .LVISC

.LcopyFR:
    CPYFR  0
    CPYFR  8
    CPYFR  16
    CPYFR  24
    CPYFR  32
    jmp    .LVISC

.LLstar:
    LSTAR  0
    LSTAR  8
    LSTAR  16
    LSTAR  24
    LSTAR  32
    jmp    .LVISC

.LRstar:
    RSTAR  0
    RSTAR  8
    RSTAR  16
    RSTAR  24
    RSTAR  32
    jmp    .LVISC

.LHLL:
    HLLV   0
    HLLV   8
    HLLV   16
    HLLV   24
    HLLV   32
    jmp    .LVISC

.LZero:
    movq   $0, -552(%rbp)
    movq   $0, -544(%rbp)
    movq   $0, -536(%rbp)
    movq   $0, -528(%rbp)
    movq   $0, -520(%rbp)

/* ---------- artificial viscosity and store ---------- */
.LVISC:
    movq   %rbx, %rax
    imulq  $56, %rax, %rax
    leaq   (%r12,%rax), %rsi           /* cell B = f   */
    leaq   -56(%rsi), %rdi             /* cell A = f-1 */
    movsd  8(%rdi), %xmm0
    subsd  8(%rsi), %xmm0              /* uA - uB */
    xorpd  %xmm1, %xmm1
    maxsd  %xmm1, %xmm0
    mulsd  -32(%rbp), %xmm0            /* cvisc * max(...) */
    movsd  %xmm0, -112(%rbp)           /* nu */
    WVEC   %rdi, -672                  /* W_A */
    WVEC   %rsi, -712                  /* W_B */

    leaq   (%rbx,%rbx,4), %rax        /* 5f */
    leaq   (%r14,%rax,8), %rax         /* &flux[5f] */
    FVV    0
    FVV    8
    FVV    16
    FVV    24
    FVV    32

    incq   %rbx
    jmp    .Lface

.Ldone:
    movq   %rbp, %rsp
    popq   %rbp
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbx
    ret

    .size spark_faceflux, .-spark_faceflux

    .section .note.GNU-stack,"",@progbits
