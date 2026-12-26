/*
 * spark_faceflux - WENO-style reconstruction, HLLC-type Riemann flux and
 * artificial viscosity, written for x86-64 Linux (System V ABI), GNU as, AT&T syntax.
 *
 * Scalar SSE2 only. No external calls. Uses a fixed stack frame (independent of n):
 * one cell at a time is reconstructed, and each face is computed as soon as its
 * left/right states are available.
 *
 * Register/argument mapping:
 *   rdi = n, rsi = q, rdx = shock, rcx = hybrid, r8 = flux
 *   xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
 */

    .text
    .globl spark_faceflux
    .type  spark_faceflux, @function

/* ---- stack frame layout (byte offsets from rsp) ---- */
    .equ N,      0
    .equ QP,     8
    .equ SHP,   16
    .equ HYB,   24
    .equ TINY,  32
    .equ SDEN,  40
    .equ SPRES, 48
    .equ CVIS,  56
    .equ FXP,   64
    .equ CC,    72          /* current cell index c            */
    .equ FLAT,  80          /* flattening coefficient          */
    .equ FB1,   88
    .equ FB2,   96
    .equ FB3,  104
    .equ FTAU, 112
    .equ FC1,  120
    .equ FC2,  128
    .equ FC3,  136
    .equ FRR,  144          /* temporary right value           */
    .equ LBUF, 152          /* left[c][0..6]  (7 doubles)      */
    .equ RBUF, 208          /* right[c][0..6] (7 doubles)      */
    .equ PBUF, 264          /* right[c-1][0..6] (7 doubles)    */
    .equ FFS,  320          /* flux accumulator (5 doubles)    */
    .equ FLS,  360          /* F_L (5)                         */
    .equ FRS,  400          /* F_R (5)                         */
    .equ ULS,  440          /* U_L (5)                         */
    .equ URS,  480          /* U_R (5)                         */
    .equ CLS,  520
    .equ CRS,  528
    .equ SLS,  536
    .equ SRS,  544
    .equ SRSL, 552
    .equ QSS,  560
    .equ PSS,  568
    .equ DDS,  576
    .equ SEL,  584
    .equ NUS,  592
    .equ FRAME, 808         /* keeps rsp 16-byte aligned       */

/* ---------------------------------------------------------------
 * ENERGY sb, dst : dst = 0.5*rho*(u^2+v^2+w^2) + re   (state at sb)
 * --------------------------------------------------------------- */
    .macro ENERGY sb, dst
    movsd \sb+8(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd \sb+16(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd \sb+24(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd C05(%rip), %xmm1
    mulsd \sb(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    addsd \sb+48(%rsp), %xmm1
    movsd %xmm1, \dst(%rsp)
    .endm

/* ---------------------------------------------------------------
 * UFLUX sb, ub, fb : U_K (5 doubles at ub) and F_K (5 doubles at fb)
 * for state K at sb.
 * --------------------------------------------------------------- */
    .macro UFLUX sb, ub, fb
    ENERGY \sb, \ub+32
    movsd \sb(%rsp), %xmm0          /* rho */
    movsd \sb+8(%rsp), %xmm1        /* u   */
    movsd \sb+16(%rsp), %xmm2       /* v   */
    movsd \sb+24(%rsp), %xmm3       /* w   */
    movsd \sb+32(%rsp), %xmm4       /* p   */
    movapd %xmm0, %xmm5
    mulsd %xmm1, %xmm5              /* rho*u */
    movsd %xmm0, \ub(%rsp)          /* U0 = rho */
    movsd %xmm5, \ub+8(%rsp)        /* U1 = rho*u */
    movapd %xmm0, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, \ub+16(%rsp)       /* U2 = rho*v */
    movapd %xmm0, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, \ub+24(%rsp)       /* U3 = rho*w */
    movsd %xmm5, \fb(%rsp)          /* F0 = rho*u */
    movapd %xmm5, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, \fb+8(%rsp)        /* F1 = rho*u*u + p */
    movapd %xmm5, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, \fb+16(%rsp)       /* F2 = rho*u*v */
    movapd %xmm5, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, \fb+24(%rsp)       /* F3 = rho*u*w */
    movsd \ub+32(%rsp), %xmm6       /* E */
    addsd %xmm4, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, \fb+32(%rsp)       /* F4 = (E+p)*u */
    .endm

/* ---------------------------------------------------------------
 * CX4 d, dst : dst = rho*0.5*(u^2+v^2+w^2) + re  for cell at d(%rdi)
 * Uses xmm0, xmm1 as temporaries.
 * --------------------------------------------------------------- */
    .macro CX4 d, dst
    movsd \d+8(%rdi), %xmm0
    mulsd %xmm0, %xmm0
    movsd \d+16(%rdi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd \d+24(%rdi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd C05(%rip), %xmm1
    mulsd \d(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    addsd \d+48(%rdi), %xmm1
    movapd %xmm1, \dst
    .endm

/* ---------------------------------------------------------------
 * FLATSTEP : one j-iteration of the flattening coefficient.
 * Operates on xmm15 (running minimum m). rbx = &q[c].
 * Offsets are relative to rbx (cell c).
 * --------------------------------------------------------------- */
    .macro FLATSTEP pp1, pm1, pp2, pm2, up1, um1, gm, pj
    movsd \pp1(%rbx), %xmm0
    subsd \pm1(%rbx), %xmm0
    andpd ABSM(%rip), %xmm0         /* d1 */
    movsd \pp2(%rbx), %xmm1
    subsd \pm2(%rbx), %xmm1
    andpd ABSM(%rip), %xmm1         /* d2 */
    maxsd TINY99(%rip), %xmm1       /* max(d2,1e-99) */
    movapd %xmm0, %xmm2
    divsd %xmm1, %xmm2              /* beta */
    movsd \gm(%rbx), %xmm3
    mulsd \pj(%rbx), %xmm3          /* gamma*p */
    movapd %xmm0, %xmm4
    divsd %xmm3, %xmm4              /* z */
    movsd C085(%rip), %xmm5
    subsd %xmm2, %xmm5              /* 0.85 - beta */
    divsd C01(%rip), %xmm5
    minsd ONEC(%rip), %xmm5
    maxsd ZEROC(%rip), %xmm5        /* g */
    movsd \up1(%rbx), %xmm6         /* u[j+1] */
    ucomisd \um1(%rbx), %xmm6       /* compare with u[j-1] */
    jae .Lfa_\@
    movsd C075(%rip), %xmm7
    subsd %xmm4, %xmm7              /* 0.75 - z */
    divsd C05(%rip), %xmm7
    minsd ONEC(%rip), %xmm7
    maxsd %xmm7, %xmm5              /* g = max(g, ...) */
    jmp .Lfb_\@
.Lfa_\@:
    movsd ONEC(%rip), %xmm5         /* g = 1 */
.Lfb_\@:
    minsd %xmm5, %xmm15             /* m = min(m, g) */
    .endm

/* ---------------------------------------------------------------
 * TINYCHK slot : if 0 < x < tiny then jump to .Lzero_face
 * --------------------------------------------------------------- */
    .macro TINYCHK slot
    movsd \slot(%rsp), %xmm0
    ucomisd ZEROC(%rip), %xmm0
    jbe .Lnz\@
    ucomisd TINY(%rsp), %xmm0
    jb .Lzero_face
.Lnz\@:
    .endm

/* ===================================================================
 * Entry point
 * =================================================================== */
spark_faceflux:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $FRAME, %rsp

    movq %rdi, N(%rsp)
    movq %rsi, QP(%rsp)
    movq %rdx, SHP(%rsp)
    movq %rcx, HYB(%rsp)
    movsd %xmm0, TINY(%rsp)
    movsd %xmm1, SDEN(%rsp)
    movsd %xmm2, SPRES(%rsp)
    movsd %xmm3, CVIS(%rsp)
    movq %r8, FXP(%rsp)
    movq $-1, CC(%rsp)

/* ---------------- loop over cells c = -1 .. n ---------------- */
.Lcell:
    /* rbx = &q[c] = q + 56*c + 224 */
    movq CC(%rsp), %rax
    imulq $56, %rax, %rax
    addq QP(%rsp), %rax
    leaq 224(%rax), %rbx

    /* ---- step 1: flattening coefficient ---- */
    movsd ONEC(%rip), %xmm15
    FLATSTEP 32, -80, 88, -136, 8, -104, -16, -24     /* j = c-1 */
    FLATSTEP 88, -24, 144, -80, 64, -48, 40, 32       /* j = c   */
    FLATSTEP 144, 32, 200, -24, 120, 8, 96, 88        /* j = c+1 */
    movsd %xmm15, FLAT(%rsp)

    /* ---- step 2: WENO reconstruction for k = 0..6 ---- */
    movq $0, %r13
.Lk:
    movsd -112(%rbx,%r13,1), %xmm0      /* s0 : cell c-2 */
    movsd -56(%rbx,%r13,1), %xmm1       /* s1 : cell c-1 */
    movsd (%rbx,%r13,1), %xmm2          /* s2 : cell c   */
    movsd 56(%rbx,%r13,1), %xmm3        /* s3 : cell c+1 */
    movsd 112(%rbx,%r13,1), %xmm4       /* s4 : cell c+2 */

    /* b1 */
    movapd %xmm1, %xmm5
    addsd %xmm1, %xmm5                  /* 2s1 */
    movapd %xmm0, %xmm6
    subsd %xmm5, %xmm6                  /* s0-2s1 */
    addsd %xmm2, %xmm6                  /* A1 = s0-2s1+s2 */
    movapd %xmm1, %xmm5
    mulsd C4(%rip), %xmm5               /* 4s1 */
    movapd %xmm0, %xmm7
    subsd %xmm5, %xmm7                  /* s0-4s1 */
    movapd %xmm2, %xmm5
    mulsd C3(%rip), %xmm5               /* 3s2 */
    addsd %xmm5, %xmm7                  /* B1 = s0-4s1+3s2 */
    mulsd %xmm6, %xmm6
    mulsd C1312(%rip), %xmm6
    mulsd %xmm7, %xmm7
    mulsd C14(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, FB1(%rsp)

    /* b2 */
    movapd %xmm2, %xmm5
    addsd %xmm2, %xmm5                  /* 2s2 */
    movapd %xmm1, %xmm6
    subsd %xmm5, %xmm6                  /* s1-2s2 */
    addsd %xmm3, %xmm6                  /* A2 = s1-2s2+s3 */
    movapd %xmm1, %xmm7
    subsd %xmm3, %xmm7                  /* s1-s3 */
    mulsd %xmm6, %xmm6
    mulsd C1312(%rip), %xmm6
    mulsd %xmm7, %xmm7
    mulsd C14(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, FB2(%rsp)

    /* b3 */
    movapd %xmm3, %xmm5
    addsd %xmm3, %xmm5                  /* 2s3 */
    movapd %xmm2, %xmm6
    subsd %xmm5, %xmm6                  /* s2-2s3 */
    addsd %xmm4, %xmm6                  /* A3 = s2-2s3+s4 */
    movapd %xmm2, %xmm7
    mulsd C3(%rip), %xmm7               /* 3s2 */
    movapd %xmm3, %xmm5
    mulsd C4(%rip), %xmm5               /* 4s3 */
    subsd %xmm5, %xmm7                  /* 3s2-4s3 */
    addsd %xmm4, %xmm7                  /* B3 = 3s2-4s3+s4 */
    mulsd %xmm6, %xmm6
    mulsd C1312(%rip), %xmm6
    mulsd %xmm7, %xmm7
    mulsd C14(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, FB3(%rsp)

    /* tau = |b1 - b3| */
    movsd FB1(%rsp), %xmm5
    subsd FB3(%rsp), %xmm5
    andpd ABSM(%rip), %xmm5
    movsd %xmm5, FTAU(%rsp)

    /* ck = 1 + tau/(bk + 1e-36) */
    movsd FB1(%rsp), %xmm5
    addsd C1E36(%rip), %xmm5
    movsd FTAU(%rsp), %xmm6
    divsd %xmm5, %xmm6
    addsd ONEC(%rip), %xmm6
    movsd %xmm6, FC1(%rsp)

    movsd FB2(%rsp), %xmm5
    addsd C1E36(%rip), %xmm5
    movsd FTAU(%rsp), %xmm6
    divsd %xmm5, %xmm6
    addsd ONEC(%rip), %xmm6
    movsd %xmm6, FC2(%rsp)

    movsd FB3(%rsp), %xmm5
    addsd C1E36(%rip), %xmm5
    movsd FTAU(%rsp), %xmm6
    divsd %xmm5, %xmm6
    addsd ONEC(%rip), %xmm6
    movsd %xmm6, FC3(%rsp)

    /* ---- right: d = (0.1, 0.6, 0.3) ---- */
    movsd FC1(%rsp), %xmm5
    mulsd D01(%rip), %xmm5
    movsd FC2(%rsp), %xmm6
    mulsd D06(%rip), %xmm6
    movsd FC3(%rsp), %xmm7
    mulsd D03(%rip), %xmm7
    movapd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    addsd %xmm7, %xmm8
    divsd %xmm8, %xmm5                  /* w1 */
    divsd %xmm8, %xmm6                  /* w2 */
    divsd %xmm8, %xmm7                  /* w3 */

    /* r_raw = w1*(2s0-7s1+11s2)/6 + w2*(-s1+5s2+2s3)/6 + w3*(2s2+5s3-s4)/6 */
    movapd %xmm0, %xmm8
    addsd %xmm0, %xmm8                  /* 2s0 */
    movapd %xmm1, %xmm9
    mulsd C7(%rip), %xmm9               /* 7s1 */
    subsd %xmm9, %xmm8
    movapd %xmm2, %xmm9
    mulsd C11(%rip), %xmm9              /* 11s2 */
    addsd %xmm9, %xmm8
    divsd C6(%rip), %xmm8
    mulsd %xmm5, %xmm8                  /* w1*p1 */

    movapd %xmm2, %xmm9
    mulsd C5(%rip), %xmm9               /* 5s2 */
    movapd %xmm3, %xmm11
    addsd %xmm3, %xmm11                 /* 2s3 */
    addsd %xmm11, %xmm9
    subsd %xmm1, %xmm9                  /* -s1+5s2+2s3 */
    divsd C6(%rip), %xmm9
    mulsd %xmm6, %xmm9                  /* w2*p2 */
    addsd %xmm9, %xmm8

    movapd %xmm2, %xmm11
    addsd %xmm2, %xmm11                 /* 2s2 */
    movapd %xmm3, %xmm12
    mulsd C5(%rip), %xmm12              /* 5s3 */
    addsd %xmm12, %xmm11
    subsd %xmm4, %xmm11                 /* 2s2+5s3-s4 */
    divsd C6(%rip), %xmm11
    mulsd %xmm7, %xmm11                 /* w3*p3 */
    addsd %xmm11, %xmm8                 /* r_raw */

    /* r = flat*r_raw + (1-flat)*s2 */
    movsd FLAT(%rsp), %xmm13
    mulsd %xmm13, %xmm8
    movsd ONEC(%rip), %xmm14
    subsd %xmm13, %xmm14
    mulsd %xmm2, %xmm14
    addsd %xmm14, %xmm8
    movsd %xmm8, FRR(%rsp)

    /* ---- left: d = (0.3, 0.6, 0.1) ---- */
    movsd FC1(%rsp), %xmm5
    mulsd D03(%rip), %xmm5
    movsd FC2(%rsp), %xmm6
    mulsd D06(%rip), %xmm6
    movsd FC3(%rsp), %xmm7
    mulsd D01(%rip), %xmm7
    movapd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    addsd %xmm7, %xmm8
    divsd %xmm8, %xmm5                  /* w1 */
    divsd %xmm8, %xmm6                  /* w2 */
    divsd %xmm8, %xmm7                  /* w3 */

    /* l_raw = w1*(-s0+5s1+2s2)/6 + w2*(2s1+5s2-s3)/6 + w3*(11s2-7s3+2s4)/6 */
    movapd %xmm1, %xmm8
    mulsd C5(%rip), %xmm8               /* 5s1 */
    movapd %xmm2, %xmm9
    addsd %xmm2, %xmm9                  /* 2s2 */
    addsd %xmm9, %xmm8
    subsd %xmm0, %xmm8                  /* -s0+5s1+2s2 */
    divsd C6(%rip), %xmm8
    mulsd %xmm5, %xmm8                  /* w1*L1 */

    movapd %xmm1, %xmm9
    addsd %xmm1, %xmm9                  /* 2s1 */
    movapd %xmm2, %xmm10
    mulsd C5(%rip), %xmm10              /* 5s2 */
    addsd %xmm10, %xmm9
    subsd %xmm3, %xmm9                  /* 2s1+5s2-s3 */
    divsd C6(%rip), %xmm9
    mulsd %xmm6, %xmm9                  /* w2*L2 */
    addsd %xmm9, %xmm8

    movapd %xmm2, %xmm10
    mulsd C11(%rip), %xmm10             /* 11s2 */
    movapd %xmm3, %xmm11
    mulsd C7(%rip), %xmm11              /* 7s3 */
    subsd %xmm11, %xmm10
    movapd %xmm4, %xmm11
    addsd %xmm4, %xmm11                 /* 2s4 */
    addsd %xmm11, %xmm10
    divsd C6(%rip), %xmm10
    mulsd %xmm7, %xmm10                 /* w3*L3 */
    addsd %xmm10, %xmm8                 /* l_raw */

    /* l = flat*l_raw + (1-flat)*s2 */
    movsd FLAT(%rsp), %xmm13
    mulsd %xmm13, %xmm8
    movsd ONEC(%rip), %xmm14
    subsd %xmm13, %xmm14
    mulsd %xmm2, %xmm14
    addsd %xmm14, %xmm8                 /* l in xmm8 */

    /* if (r - s2)*(s2 - l) <= 0 then r = l = s2 */
    movsd FRR(%rsp), %xmm9
    movapd %xmm9, %xmm10
    subsd %xmm2, %xmm10                 /* r - s2 */
    movapd %xmm2, %xmm11
    subsd %xmm8, %xmm11                 /* s2 - l */
    mulsd %xmm11, %xmm10
    ucomisd ZEROC(%rip), %xmm10
    ja .Lkeep
    movapd %xmm2, %xmm9
    movapd %xmm2, %xmm8
.Lkeep:
    movsd %xmm9, RBUF(%rsp,%r13,1)
    movsd %xmm8, LBUF(%rsp,%r13,1)

    addq $8, %r13
    cmpq $56, %r13
    jb .Lk

    /* clamp: rho >= smalldens, p >= smallpres (both L and R states) */
    movsd SDEN(%rsp), %xmm0
    movsd RBUF+0(%rsp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, RBUF+0(%rsp)
    movsd LBUF+0(%rsp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, LBUF+0(%rsp)
    movsd SPRES(%rsp), %xmm0
    movsd RBUF+32(%rsp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, RBUF+32(%rsp)
    movsd LBUF+32(%rsp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, LBUF+32(%rsp)

    /* ---- face f = c (only for c >= 0): L = PBUF = right[c-1], R = LBUF = left[c] ---- */
    movq CC(%rsp), %rax
    testq %rax, %rax
    js .Lcopy

    TINYCHK PBUF+0
    TINYCHK LBUF+0
    TINYCHK PBUF+32
    TINYCHK LBUF+32

    /* c_L, c_R */
    movsd PBUF+40(%rsp), %xmm0
    mulsd PBUF+32(%rsp), %xmm0
    divsd PBUF+0(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, CLS(%rsp)
    movsd LBUF+40(%rsp), %xmm0
    mulsd LBUF+32(%rsp), %xmm0
    divsd LBUF+0(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, CRS(%rsp)

    /* U_K and F_K for K = L and K = R */
    UFLUX PBUF, ULS, FLS
    UFLUX LBUF, URS, FRS

    /* S_L = min(uL - cL, uR - cR), S_R = max(uL + cL, uR + cR) */
    movsd PBUF+8(%rsp), %xmm0
    subsd CLS(%rsp), %xmm0
    movsd LBUF+8(%rsp), %xmm1
    subsd CRS(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, SLS(%rsp)
    movsd PBUF+8(%rsp), %xmm0
    addsd CLS(%rsp), %xmm0
    movsd LBUF+8(%rsp), %xmm1
    addsd CRS(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, SRS(%rsp)

    /* hybrid switch: use HLL-type average only if a shock is adjacent */
    cmpq $0, HYB(%rsp)
    je .Lnohyb
    movq CC(%rsp), %rax
    movq SHP(%rsp), %rcx
    cmpq $0, (%rcx,%rax,8)              /* shock[f]   = cell f-1 */
    jne .Lhyb
    cmpq $0, 8(%rcx,%rax,8)             /* shock[f+1] = cell f   */
    jne .Lhyb

.Lnohyb:
    movsd SLS(%rsp), %xmm0
    ucomisd ZEROC(%rip), %xmm0
    jae .LcopyFL                        /* SL >= 0 : F = F_L */

    /* qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) / (rhoR*(SR-uR) - rhoL*(SL-uL)) */
    movsd LBUF+0(%rsp), %xmm0
    mulsd LBUF+8(%rsp), %xmm0           /* rhoR*uR */
    movsd SRS(%rsp), %xmm1
    subsd LBUF+8(%rsp), %xmm1           /* SR-uR */
    mulsd %xmm1, %xmm0                  /* A1 */
    movsd PBUF+0(%rsp), %xmm2
    mulsd PBUF+8(%rsp), %xmm2           /* rhoL*uL */
    movsd SLS(%rsp), %xmm3
    subsd PBUF+8(%rsp), %xmm3           /* SL-uL */
    mulsd %xmm3, %xmm2                  /* A2 */
    subsd %xmm2, %xmm0                  /* A1-A2 */
    addsd PBUF+32(%rsp), %xmm0          /* + pL */
    subsd LBUF+32(%rsp), %xmm0          /* - pR */
    movsd LBUF+0(%rsp), %xmm4
    mulsd %xmm1, %xmm4                  /* rhoR*(SR-uR) */
    movsd PBUF+0(%rsp), %xmm5
    mulsd %xmm3, %xmm5                  /* rhoL*(SL-uL) */
    subsd %xmm5, %xmm4                  /* denominator */
    divsd %xmm4, %xmm0                  /* qs */
    movsd %xmm0, QSS(%rsp)

    /* ps = rhoL*(SL-uL)*(qs-uL) + pL */
    movsd PBUF+0(%rsp), %xmm0
    movsd SLS(%rsp), %xmm1
    subsd PBUF+8(%rsp), %xmm1           /* SL-uL */
    mulsd %xmm1, %xmm0
    movsd QSS(%rsp), %xmm1
    subsd PBUF+8(%rsp), %xmm1           /* qs-uL */
    mulsd %xmm1, %xmm0
    addsd PBUF+32(%rsp), %xmm0
    movsd %xmm0, PSS(%rsp)

    /* choose K */
    movsd QSS(%rsp), %xmm0
    ucomisd ZEROC(%rip), %xmm0
    jae .LselL                          /* qs >= 0 : K = L, S = SL */
    movsd SRS(%rsp), %xmm0
    ucomisd ZEROC(%rip), %xmm0
    jae .LselR                          /* SR >= 0 : K = R, S = SR */
    jmp .LcopyFR                        /* otherwise F = F_R */

.LselL:
    movsd SLS(%rsp), %xmm0
    movsd %xmm0, SEL(%rsp)
    leaq PBUF(%rsp), %r12
    leaq ULS(%rsp), %r13
    leaq FLS(%rsp), %r14
    jmp .Lcommon

.LselR:
    movsd SRS(%rsp), %xmm0
    movsd %xmm0, SEL(%rsp)
    leaq LBUF(%rsp), %r12
    leaq URS(%rsp), %r13
    leaq FRS(%rsp), %r14

.Lcommon:
    /* d = S - qs */
    movsd SEL(%rsp), %xmm0
    subsd QSS(%rsp), %xmm0
    movsd %xmm0, DDS(%rsp)

    movsd SEL(%rsp), %xmm7              /* S */
    movapd %xmm7, %xmm8
    subsd 8(%r12), %xmm8                /* S - u_K */
    movsd DDS(%rsp), %xmm9              /* d */
    movsd QSS(%rsp), %xmm10             /* qs */

    /* F0 = F_K0 + S*(Us0 - U_K0),  Us0 = rho*(S-u)/d */
    movsd (%r12), %xmm0
    mulsd %xmm8, %xmm0
    divsd %xmm9, %xmm0
    movapd %xmm0, %xmm1
    subsd (%r13), %xmm1
    mulsd %xmm7, %xmm1
    addsd (%r14), %xmm1
    movsd %xmm1, FFS+0(%rsp)

    /* F1, Us1 = Us0*qs */
    movapd %xmm0, %xmm1
    mulsd %xmm10, %xmm1
    subsd 8(%r13), %xmm1
    mulsd %xmm7, %xmm1
    addsd 8(%r14), %xmm1
    movsd %xmm1, FFS+8(%rsp)

    /* F2, Us2 = rho*v*(S-u)/d */
    movsd (%r12), %xmm0
    mulsd 16(%r12), %xmm0
    mulsd %xmm8, %xmm0
    divsd %xmm9, %xmm0
    subsd 16(%r13), %xmm0
    mulsd %xmm7, %xmm0
    addsd 16(%r14), %xmm0
    movsd %xmm0, FFS+16(%rsp)

    /* F3, Us3 = rho*w*(S-u)/d */
    movsd (%r12), %xmm0
    mulsd 24(%r12), %xmm0
    mulsd %xmm8, %xmm0
    divsd %xmm9, %xmm0
    subsd 24(%r13), %xmm0
    mulsd %xmm7, %xmm0
    addsd 24(%r14), %xmm0
    movsd %xmm0, FFS+24(%rsp)

    /* F4, Us4 = E*(S-u)/d + (ps*qs - p*u)/d */
    movsd 32(%r13), %xmm0               /* E_K */
    mulsd %xmm8, %xmm0
    divsd %xmm9, %xmm0
    movsd PSS(%rsp), %xmm1
    mulsd %xmm10, %xmm1                 /* ps*qs */
    movsd 32(%r12), %xmm2
    mulsd 8(%r12), %xmm2                /* p*u */
    subsd %xmm2, %xmm1
    divsd %xmm9, %xmm1
    addsd %xmm1, %xmm0                  /* Us4 */
    subsd 32(%r13), %xmm0
    mulsd %xmm7, %xmm0
    addsd 32(%r14), %xmm0
    movsd %xmm0, FFS+32(%rsp)
    jmp .Lvisc

/* ---- hybrid branch ---- */
.Lhyb:
    movsd SLS(%rsp), %xmm0
    ucomisd ZEROC(%rip), %xmm0
    ja .LcopyFL                         /* SL > 0 : F = F_L */
    movsd SRS(%rsp), %xmm0
    ucomisd ZEROC(%rip), %xmm0
    jb .LcopyFR                         /* SR < 0 : F = F_R */

    /* F = (SR*F_L - SL*F_R + SR*SL*(U_R-U_L)) / (SR-SL) */
    movsd SRS(%rsp), %xmm0
    mulsd SLS(%rsp), %xmm0
    movsd %xmm0, SRSL(%rsp)
    movsd SRS(%rsp), %xmm1
    subsd SLS(%rsp), %xmm1
    movsd %xmm1, DDS(%rsp)
    xorq %r13, %r13
.Lhl:
    movsd SRS(%rsp), %xmm0
    mulsd FLS(%rsp,%r13,1), %xmm0       /* SR*F_L */
    movsd SLS(%rsp), %xmm1
    mulsd FRS(%rsp,%r13,1), %xmm1       /* SL*F_R */
    subsd %xmm1, %xmm0
    movsd URS(%rsp,%r13,1), %xmm2
    subsd ULS(%rsp,%r13,1), %xmm2       /* U_R - U_L */
    mulsd SRSL(%rsp), %xmm2
    addsd %xmm2, %xmm0
    divsd DDS(%rsp), %xmm0
    movsd %xmm0, FFS(%rsp,%r13,1)
    addq $8, %r13
    cmpq $40, %r13
    jne .Lhl
    jmp .Lvisc

/* ---- flux copy / zero helpers ---- */
.LcopyFL:
    xorq %r13, %r13
.LcFL:
    movsd FLS(%rsp,%r13,1), %xmm0
    movsd %xmm0, FFS(%rsp,%r13,1)
    addq $8, %r13
    cmpq $40, %r13
    jb .LcFL
    jmp .Lvisc

.LcopyFR:
    xorq %r13, %r13
.LcFR:
    movsd FRS(%rsp,%r13,1), %xmm0
    movsd %xmm0, FFS(%rsp,%r13,1)
    addq $8, %r13
    cmpq $40, %r13
    jb .LcFR
    jmp .Lvisc

.Lzero_face:
    xorpd %xmm0, %xmm0
    movsd %xmm0, FFS+0(%rsp)
    movsd %xmm0, FFS+8(%rsp)
    movsd %xmm0, FFS+16(%rsp)
    movsd %xmm0, FFS+24(%rsp)
    movsd %xmm0, FFS+32(%rsp)
    jmp .Lvisc

/* ---- step 4: artificial viscosity, flux[f] = F + nu*(C_A - C_B) ---- */
.Lvisc:
    /* rdi = &q[c] (B = cell f = c), A = cell f-1 at -56(%rdi) */
    movq CC(%rsp), %rax
    imulq $56, %rax, %rax
    addq QP(%rsp), %rax
    leaq 224(%rax), %rdi
    /* r8 = flux + 5*f (doubles) */
    movq CC(%rsp), %rax
    imulq $40, %rax, %rax
    addq FXP(%rsp), %rax
    movq %rax, %r8

    /* nu = cvisc * max(u_A - u_B, 0) */
    movsd -48(%rdi), %xmm0
    subsd 8(%rdi), %xmm0
    maxsd ZEROC(%rip), %xmm0
    mulsd CVIS(%rsp), %xmm0
    movsd %xmm0, NUS(%rsp)

    /* component 0: mass */
    movsd -56(%rdi), %xmm0
    subsd 0(%rdi), %xmm0
    mulsd NUS(%rsp), %xmm0
    addsd FFS+0(%rsp), %xmm0
    movsd %xmm0, 0(%r8)

    /* component 1: x-momentum */
    movsd -56(%rdi), %xmm0
    mulsd -48(%rdi), %xmm0
    movsd 0(%rdi), %xmm1
    mulsd 8(%rdi), %xmm1
    subsd %xmm1, %xmm0
    mulsd NUS(%rsp), %xmm0
    addsd FFS+8(%rsp), %xmm0
    movsd %xmm0, 8(%r8)

    /* component 2: y-momentum */
    movsd -56(%rdi), %xmm0
    mulsd -40(%rdi), %xmm0
    movsd 0(%rdi), %xmm1
    mulsd 16(%rdi), %xmm1
    subsd %xmm1, %xmm0
    mulsd NUS(%rsp), %xmm0
    addsd FFS+16(%rsp), %xmm0
    movsd %xmm0, 16(%r8)

    /* component 3: z-momentum */
    movsd -56(%rdi), %xmm0
    mulsd -32(%rdi), %xmm0
    movsd 0(%rdi), %xmm1
    mulsd 24(%rdi), %xmm1
    subsd %xmm1, %xmm0
    mulsd NUS(%rsp), %xmm0
    addsd FFS+24(%rsp), %xmm0
    movsd %xmm0, 24(%r8)

    /* component 4: energy */
    CX4 -56, %xmm2
    CX4 0, %xmm3
    subsd %xmm3, %xmm2
    mulsd NUS(%rsp), %xmm2
    addsd FFS+32(%rsp), %xmm2
    movsd %xmm2, 32(%r8)

/* ---- shift right[c] -> right[c-1] for the next face ---- */
.Lcopy:
    xorq %r13, %r13
.Lcp:
    movsd RBUF(%rsp,%r13,1), %xmm0
    movsd %xmm0, PBUF(%rsp,%r13,1)
    addq $8, %r13
    cmpq $56, %r13
    jb .Lcp

    incq CC(%rsp)
    movq CC(%rsp), %rax
    cmpq N(%rsp), %rax
    jle .Lcell

/* ---- epilogue ---- */
    addq $FRAME, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size spark_faceflux, .-spark_faceflux

/* ===================================================================
 * Constants
 * =================================================================== */
    .section .rodata
    .balign 16
ABSM:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .balign 8
C1312:  .double 1.0833333333333333      /* 13/12 */
C14:    .double 0.25
C1E36:  .double 1e-36
C3:     .double 3.0
C4:     .double 4.0
C5:     .double 5.0
C6:     .double 6.0
C7:     .double 7.0
C11:    .double 11.0
ONEC:   .double 1.0
ZEROC:  .double 0.0
C01:    .double 0.09999999999999997779553950749686919152736663818359375  /* 0.85-0.75 */
C085:   .double 0.85
C075:   .double 0.75
C05:    .double 0.5
TINY99: .double 1e-99
D01:    .double 0.1
D03:    .double 0.3
D06:    .double 0.6

    .section .note.GNU-stack,"",@progbits
