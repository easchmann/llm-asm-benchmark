/* ni_faceflux.S  —  x86-64 GNU as, AT&T syntax, System V ABI.
 * Pure SSE2 scalar implementation. No external calls, no AVX-512.
 */
    .text

/* ---- stack frame offsets (relative to rbp) ---- */
    .equ F_hybrid,    -24
    .equ F_tiny,      -32
    .equ F_smalldens, -40
    .equ F_smallpres, -48
    .equ F_cvisc,     -56
    .equ F_shock,     -64
    .equ F_coeffA,    -72
    .equ F_coeffB,    -80
    .equ F_L0,  -88
    .equ F_L1,  -96
    .equ F_L2,  -104
    .equ F_L3,  -112
    .equ F_L4,  -120
    .equ F_L5,  -128
    .equ F_L6,  -136
    .equ F_R0,  -144
    .equ F_R1,  -152
    .equ F_R2,  -160
    .equ F_R3,  -168
    .equ F_R4,  -176
    .equ F_R5,  -184
    .equ F_R6,  -192
    .equ F_sc0, -200
    .equ F_sc1, -208
    .equ F_b1,  -216
    .equ F_b2,  -224
    .equ F_b3,  -232
    .equ F_c1,  -240
    .equ F_c2,  -248
    .equ F_c3,  -256
    .equ F_p1,  -264
    .equ F_p2,  -272
    .equ F_p3,  -280
    .equ F_SL,  -288
    .equ F_SR,  -296
    .equ F_FL0, -304
    .equ F_FL1, -312
    .equ F_FL2, -320
    .equ F_FL3, -328
    .equ F_FL4, -336
    .equ F_FR0, -344
    .equ F_FR1, -352
    .equ F_FR2, -360
    .equ F_FR3, -368
    .equ F_FR4, -376
    .equ F_UL0, -384
    .equ F_UL1, -392
    .equ F_UL2, -400
    .equ F_UL3, -408
    .equ F_UL4, -416
    .equ F_UR0, -424
    .equ F_UR1, -432
    .equ F_UR2, -440
    .equ F_UR3, -448
    .equ F_UR4, -456

/* ------------------------------------------------------------------ */
/* WENO smoothness indicators, tau and c1..c3 for one variable.        */
/* Leaves b1..b3, tau, c1..c3 in stack slots. Uses xmm0..xmm7.         */
/* ------------------------------------------------------------------ */
.macro WENOBETA cbase, voff
    movsd   8*\voff-112(\cbase), %xmm0
    movsd   8*\voff-56(\cbase),  %xmm1
    movsd   8*\voff(\cbase),     %xmm2
    movsd   8*\voff+56(\cbase),  %xmm3
    movsd   8*\voff+112(\cbase), %xmm4
    /* b1 */
    movapd  %xmm1, %xmm5
    addsd   %xmm1, %xmm5            /* 2*s1 */
    movapd  %xmm0, %xmm6
    subsd   %xmm5, %xmm6            /* s0-2s1 */
    addsd   %xmm2, %xmm6            /* +s2 */
    movapd  %xmm6, %xmm7
    mulsd   %xmm6, %xmm7
    mulsd   .Lc13_12(%rip), %xmm7
    addsd   %xmm5, %xmm5            /* 4*s1 */
    movapd  %xmm0, %xmm6
    subsd   %xmm5, %xmm6            /* s0-4s1 */
    movapd  %xmm2, %xmm5
    addsd   %xmm2, %xmm5
    addsd   %xmm2, %xmm5            /* 3*s2 */
    addsd   %xmm5, %xmm6            /* +  -> t2 */
    mulsd   %xmm6, %xmm6
    mulsd   .Lc0_25(%rip), %xmm6
    addsd   %xmm7, %xmm6
    movsd   %xmm6, F_b1(%rbp)
    /* b2 */
    movapd  %xmm2, %xmm5
    addsd   %xmm2, %xmm5            /* 2*s2 */
    movapd  %xmm1, %xmm6
    subsd   %xmm5, %xmm6            /* s1-2s2 */
    addsd   %xmm3, %xmm6            /* +s3 */
    movapd  %xmm6, %xmm7
    mulsd   %xmm6, %xmm7
    mulsd   .Lc13_12(%rip), %xmm7
    movapd  %xmm1, %xmm6
    subsd   %xmm3, %xmm6            /* s1-s3 */
    mulsd   %xmm6, %xmm6
    mulsd   .Lc0_25(%rip), %xmm6
    addsd   %xmm7, %xmm6
    movsd   %xmm6, F_b2(%rbp)
    /* b3 */
    movapd  %xmm3, %xmm5
    addsd   %xmm3, %xmm5            /* 2*s3 */
    movapd  %xmm2, %xmm6
    subsd   %xmm5, %xmm6            /* s2-2s3 */
    addsd   %xmm4, %xmm6            /* +s4 */
    movapd  %xmm6, %xmm7
    mulsd   %xmm6, %xmm7
    mulsd   .Lc13_12(%rip), %xmm7
    addsd   %xmm5, %xmm5            /* 4*s3 */
    movapd  %xmm2, %xmm6
    addsd   %xmm2, %xmm6
    addsd   %xmm2, %xmm6            /* 3*s2 */
    subsd   %xmm5, %xmm6            /* 3s2-4s3 */
    addsd   %xmm4, %xmm6            /* +s4 */
    mulsd   %xmm6, %xmm6
    mulsd   .Lc0_25(%rip), %xmm6
    addsd   %xmm7, %xmm6
    movsd   %xmm6, F_b3(%rbp)
    /* tau = |b1 - b3| */
    movsd   F_b1(%rbp), %xmm0
    subsd   F_b3(%rbp), %xmm0
    andpd   .Labsmask(%rip), %xmm0
    movsd   %xmm0, F_c1(%rbp)       /* temporarly */
    /* c1 = 1 + tau/(b1+eps) */
    movsd   F_c1(%rbp), %xmm0
    movsd   F_b1(%rbp), %xmm1
    addsd   .Lcep36(%rip), %xmm1
    divsd   %xmm1, %xmm0
    addsd   .Lc1(%rip), %xmm0
    movsd   %xmm0, F_c1(%rbp)
    /* c2 = 1 + tau/(b2+eps) */
    movsd   F_c1(%rbp), %xmm0
    movsd   F_b2(%rbp), %xmm1
    addsd   .Lcep36(%rip), %xmm1
    divsd   %xmm1, %xmm0
    addsd   .Lc1(%rip), %xmm0
    movsd   %xmm0, F_c2(%rbp)
    /* c3 = 1 + tau/(b3+eps) */
    movsd   F_c2(%rbp), %xmm0
    movsd   F_b3(%rbp), %xmm1
    addsd   .Lcep36(%rip), %xmm1
    divsd   %xmm1, %xmm0
    addsd   .Lc1(%rip), %xmm0
    movsd   %xmm0, F_c3(%rbp)
.endm

/* ------------------------------------------------------------------ */
/* Full WENO reconstruction of both face values of one variable of    */
/* one cell; flattening mix and monotonicity test included.           */
/* \rs receives the right-face value, \ls the left-face value.        */
/* ------------------------------------------------------------------ */
.macro RECON cbase, voff, coef, rs, ls
    WENOBETA \cbase, \voff
    /* reload s0..s4 (clobbered above) */
    movsd   8*\voff-112(\cbase), %xmm0
    movsd   8*\voff-56(\cbase),  %xmm1
    movsd   8*\voff(\cbase),     %xmm2
    movsd   8*\voff+56(\cbase),  %xmm3
    movsd   8*\voff+112(\cbase), %xmm4
    /* ---- right-face stencils ---- */
    movapd  %xmm0, %xmm5
    addsd   %xmm0, %xmm5            /* 2s0 */
    movapd  %xmm1, %xmm6
    mulsd   .Lc7(%rip), %xmm6       /* 7s1 */
    subsd   %xmm6, %xmm5
    movapd  %xmm2, %xmm6
    mulsd   .Lc11(%rip), %xmm6      /* 11s2 */
    addsd   %xmm6, %xmm5
    divsd   .Lc6(%rip), %xmm5
    movsd   %xmm5, F_p1(%rbp)
    movapd  %xmm2, %xmm5
    mulsd   .Lc5(%rip), %xmm5       /* 5s2 */
    movapd  %xmm3, %xmm6
    addsd   %xmm3, %xmm6            /* 2s3 */
    subsd   %xmm1, %xmm6            /* 2s3 - s1 */
    addsd   %xmm6, %xmm5
    divsd   .Lc6(%rip), %xmm5
    movsd   %xmm5, F_p2(%rbp)
    movapd  %xmm2, %xmm5
    addsd   %xmm2, %xmm5            /* 2s2 */
    movapd  %xmm3, %xmm6
    mulsd   .Lc5(%rip), %xmm6       /* 5s3 */
    addsd   %xmm6, %xmm5
    subsd   %xmm4, %xmm5            /* -s4 */
    divsd   .Lc6(%rip), %xmm5
    movsd   %xmm5, F_p3(%rbp)
    /* right numerator with weights 0.1c1, 0.6c2, 0.3c3 */
    movsd   F_p1(%rbp), %xmm5
    mulsd   .Lc0_1(%rip), %xmm5
    mulsd   F_c1(%rbp), %xmm5
    movsd   F_p2(%rbp), %xmm6
    mulsd   .Lc0_6(%rip), %xmm6
    mulsd   F_c2(%rbp), %xmm6
    addsd   %xmm6, %xmm5
    movsd   F_p3(%rbp), %xmm6
    mulsd   .Lc0_3(%rip), %xmm6
    mulsd   F_c3(%rbp), %xmm6
    addsd   %xmm6, %xmm5
    /* right weight sum */
    movsd   F_c1(%rbp), %xmm6
    mulsd   .Lc0_1(%rip), %xmm6
    movsd   F_c2(%rbp), %xmm7
    mulsd   .Lc0_6(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   F_c3(%rbp), %xmm7
    mulsd   .Lc0_3(%rip), %xmm7
    addsd   %xmm7, %xmm6
    divsd   %xmm6, %xmm5
    movsd   %xmm5, \rs(%rbp)
    /* ---- left-face stencils ---- */
    movapd  %xmm1, %xmm5
    mulsd   .Lc5(%rip), %xmm5       /* 5s1 */
    movapd  %xmm2, %xmm6
    addsd   %xmm2, %xmm6            /* 2s2 */
    subsd   %xmm0, %xmm5            /* 5s1 - s0 */
    addsd   %xmm6, %xmm5
    divsd   .Lc6(%rip), %xmm5
    movsd   %xmm5, F_p1(%rbp)
    movapd  %xmm1, %xmm5
    addsd   %xmm1, %xmm5            /* 2s1 */
    movapd  %xmm2, %xmm6
    mulsd   .Lc5(%rip), %xmm6       /* 5s2 */
    addsd   %xmm6, %xmm5
    subsd   %xmm3, %xmm5            /* -s3 */
    divsd   .Lc6(%rip), %xmm5
    movsd   %xmm5, F_p2(%rbp)
    movapd  %xmm2, %xmm5
    mulsd   .Lc11(%rip), %xmm5      /* 11s2 */
    movapd  %xmm3, %xmm6
    mulsd   .Lc7(%rip), %xmm6       /* 7s3 */
    subsd   %xmm6, %xmm5
    movapd  %xmm4, %xmm6
    addsd   %xmm4, %xmm6            /* 2s4 */
    addsd   %xmm6, %xmm5
    divsd   .Lc6(%rip), %xmm5
    movsd   %xmm5, F_p3(%rbp)
    /* left numerator with weights 0.3c1, 0.6c2, 0.1c3 */
    movsd   F_p1(%rbp), %xmm5
    mulsd   .Lc0_3(%rip), %xmm5
    mulsd   F_c1(%rbp), %xmm5
    movsd   F_p2(%rbp), %xmm6
    mulsd   .Lc0_6(%rip), %xmm6
    mulsd   F_c2(%rbp), %xmm6
    addsd   %xmm6, %xmm5
    movsd   F_p3(%rbp), %xmm6
    mulsd   .Lc0_1(%rip), %xmm6
    mulsd   F_c3(%rbp), %xmm6
    addsd   %xmm6, %xmm5
    /* left weight sum */
    movsd   F_c1(%rbp), %xmm6
    mulsd   .Lc0_3(%rip), %xmm6
    movsd   F_c2(%rbp), %xmm7
    mulsd   .Lc0_6(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   F_c3(%rbp), %xmm7
    mulsd   .Lc0_1(%rip), %xmm7
    addsd   %xmm7, %xmm6
    divsd   %xmm6, %xmm5
    movsd   %xmm5, \ls(%rbp)
    /* ---- mix with flattening coefficient ---- */
    movsd   \coef(%rbp), %xmm6
    movsd   .Lc1(%rip), %xmm7
    subsd   %xmm6, %xmm7            /* 1 - coeff */
    mulsd   8*\voff(\cbase), %xmm7  /* (1-coeff)*s2 */
    movsd   \rs(%rbp), %xmm5
    mulsd   %xmm6, %xmm5
    addsd   %xmm7, %xmm5
    movsd   %xmm5, \rs(%rbp)
    movsd   \ls(%rbp), %xmm5
    mulsd   %xmm6, %xmm5
    addsd   %xmm7, %xmm5
    movsd   %xmm5, \ls(%rbp)
    /* ---- monotonicity: (R-s2)*(s2-L) <= 0 -> both = s2 ---- */
    movsd   8*\voff(\cbase), %xmm6
    movsd   \rs(%rbp), %xmm5
    subsd   %xmm6, %xmm5            /* R - s2 */
    subsd   \ls(%rbp), %xmm6        /* s2 - L */
    mulsd   %xmm6, %xmm5
    comisd  .Lc0(%rip), %xmm5
    ja 9f
    movsd   8*\voff(\cbase), %xmm5
    movsd   %xmm5, \rs(%rbp)
    movsd   %xmm5, \ls(%rbp)
9:
.endm

/* ------------------------------------------------------------------ */
/* Flattening coefficient of one cell -> \os.                         */
/* ------------------------------------------------------------------ */
.macro FLATTEN cbase, os
    movsd   88(\cbase), %xmm0       /* p(c+1) */
    movsd   -24(\cbase), %xmm1      /* p(c-1) */
    subsd   %xmm1, %xmm0
    andpd   .Labsmask(%rip), %xmm0  /* d */
    movapd  %xmm0, %xmm4
    movsd   144(\cbase), %xmm1      /* p(c+2) */
    movsd   -80(\cbase), %xmm2      /* p(c-2) */
    subsd   %xmm2, %xmm1
    andpd   .Labsmask(%rip), %xmm1
    maxsd   .Lc1e99(%rip), %xmm1
    divsd   %xmm1, %xmm4            /* b = d/denom */
    movsd   40(\cbase), %xmm1       /* gamma(c) */
    mulsd   32(\cbase), %xmm1       /* gamma*p(c) */
    divsd   %xmm1, %xmm0            /* z = d/(gamma*p) */
    movsd   64(\cbase), %xmm2       /* u(c+1) */
    comisd  8(\cbase), %xmm2        /* u(c+1) vs u(c) */
    jnb 7f
    movsd   .Lc0_85(%rip), %xmm2
    subsd   %xmm4, %xmm2            /* 0.85 - b */
    divsd   .Lc0_10(%rip), %xmm2
    maxsd   .Lc0(%rip), %xmm2
    minsd   .Lc1(%rip), %xmm2       /* t1 in [0,1] */
    movsd   .Lc0_75(%rip), %xmm3
    subsd   %xmm0, %xmm3            /* 0.75 - z */
    divsd   .Lc0_50(%rip), %xmm3
    minsd   .Lc1(%rip), %xmm3       /* t2 capped at 1 */
    maxsd   %xmm3, %xmm2
    jmp 8f
7:  movsd   .Lc1(%rip), %xmm2
8:  movsd   %xmm2, \os(%rbp)
.endm

/* ------------------------------------------------------------------ */
    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0xffffffffffffffff
.Lc0:      .double 0.0
.Lc1:      .double 1.0
.Lc0_5:    .double 0.5
.Lc5:      .double 5.0
.Lc6:      .double 6.0
.Lc7:      .double 7.0
.Lc11:     .double 11.0
.Lc13_12:  .double 1.0833333333333333
.Lc0_25:   .double 0.25
.Lc0_1:    .double 0.1
.Lc0_6:    .double 0.6
.Lc0_3:    .double 0.3
.Lcep36:   .double 1e-36
.Lc1e99:   .double 1e-99
.Lc0_85:   .double 0.85
.Lc0_75:   .double 0.75
.Lc0_10:   .double 0.10
.Lc0_50:   .double 0.50

    .text
    .globl ni_faceflux
    .type  ni_faceflux, @function
ni_faceflux:
    push   %rbp
    mov    %rsp, %rbp
    sub    $464, %rsp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rdi, %rbx               /* n */
    mov    %rsi, %r12               /* q */
    mov    %rdx, %r14               /* shock */
    mov    %rcx, F_hybrid(%rbp)     /* hybrid */
    movsd  %xmm0, F_tiny(%rbp)
    movsd  %xmm1, F_smalldens(%rbp)
    movsd  %xmm2, F_smallpres(%rbp)
    movsd  %xmm3, F_cvisc(%rbp)
    mov    %r8, %r13                /* flux */

    xor    %r15d, %r15d             /* f = 0 */
.Lface:
    /* r9 = flux + 40*f */
    mov    %r15, %r9
    imul   $40, %r9, %r9
    add    %r13, %r9
    /* rax = &cell(f-1) var0, rcx = &cell(f) var0 */
    mov    %r15, %rax
    imul   $56, %rax, %rax
    add    %r12, %rax
    add    $112, %rax
    mov    %rax, %rcx
    add    $56, %rcx

    /* 1. flattening coefficients of cells f-1 and f */
    FLATTEN %rax, F_coeffA
    FLATTEN %rcx, F_coeffB

    /* 2. reconstruction: right-face states of cell f-1 -> L */
    RECON  %rax, 0, F_coeffA, F_L0, F_sc0
    RECON  %rax, 1, F_coeffA, F_L1, F_sc0
    RECON  %rax, 2, F_coeffA, F_L2, F_sc0
    RECON  %rax, 3, F_coeffA, F_L3, F_sc0
    RECON  %rax, 4, F_coeffA, F_L4, F_sc0
    RECON  %rax, 5, F_coeffA, F_L5, F_sc0
    RECON  %rax, 6, F_coeffA, F_L6, F_sc0
    /* left-face states of cell f -> R */
    RECON  %rcx, 0, F_coeffB, F_sc1, F_R0
    RECON  %rcx, 1, F_coeffB, F_sc1, F_R1
    RECON  %rcx, 2, F_coeffB, F_sc1, F_R2
    RECON  %rcx, 3, F_coeffB, F_sc1, F_R3
    RECON  %rcx, 4, F_coeffB, F_sc1, F_R4
    RECON  %rcx, 5, F_coeffB, F_sc1, F_R5
    RECON  %rcx, 6, F_coeffB, F_sc1, F_R6

    /* --- floor density / pressure of the face states --- */
    movsd  F_L0(%rbp), %xmm0
    maxsd  F_smalldens(%rbp), %xmm0
    movsd  %xmm0, F_L0(%rbp)
    movsd  F_L4(%rbp), %xmm0
    maxsd  F_smallpres(%rbp), %xmm0
    movsd  %xmm0, F_L4(%rbp)
    movsd  F_R0(%rbp), %xmm0
    maxsd  F_smalldens(%rbp), %xmm0
    movsd  %xmm0, F_R0(%rbp)
    movsd  F_R4(%rbp), %xmm0
    maxsd  F_smallpres(%rbp), %xmm0
    movsd  %xmm0, F_R4(%rbp)

    /* --- tiny check: any of rhoL,pL,rhoR,pR < tiny -> zero flux --- */
    movsd  F_tiny(%rbp), %xmm2
    movsd  F_L0(%rbp), %xmm3
    comisd %xmm2, %xmm3
    jb .Lzeroflux
    movsd  F_L4(%rbp), %xmm3
    comisd %xmm2, %xmm3
    jb .Lzeroflux
    movsd  F_R0(%rbp), %xmm3
    comisd %xmm2, %xmm3
    jb .Lzeroflux
    movsd  F_R4(%rbp), %xmm3
    comisd %xmm2, %xmm3
    jb .Lzeroflux

    /* --- left conserved vector and physical flux --- */
    movsd  F_L0(%rbp), %xmm0
    movsd  %xmm0, F_UL0(%rbp)
    mulsd  F_L1(%rbp), %xmm0         /* rho*u */
    movsd  %xmm0, F_UL1(%rbp)
    movsd  %xmm0, F_FL0(%rbp)
    movsd  F_L0(%rbp), %xmm0
    mulsd  F_L2(%rbp), %xmm0         /* rho*v */
    movsd  %xmm0, F_UL2(%rbp)
    mulsd  F_L1(%rbp), %xmm0
    movsd  %xmm0, F_FL2(%rbp)
    movsd  F_L0(%rbp), %xmm0
    mulsd  F_L3(%rbp), %xmm0         /* rho*w */
    movsd  %xmm0, F_UL3(%rbp)
    mulsd  F_L1(%rbp), %xmm0
    movsd  %xmm0, F_FL3(%rbp)
    movsd  F_L1(%rbp), %xmm0
    mulsd  %xmm0, %xmm0              /* u^2 */
    movsd  F_L2(%rbp), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    movsd  F_L3(%rbp), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    mulsd  F_L0(%rbp), %xmm0
    mulsd  .Lc0_5(%rip), %xmm0
    addsd  F_L6(%rbp), %xmm0         /* E */
    movsd  %xmm0, F_UL4(%rbp)
    movsd  F_UL1(%rbp), %xmm0
    mulsd  F_L1(%rbp), %xmm0
    addsd  F_L4(%rbp), %xmm0
    movsd  %xmm0, F_FL1(%rbp)
    movsd  F_UL4(%rbp), %xmm0
    addsd  F_L4(%rbp), %xmm0
    mulsd  F_L1(%rbp), %xmm0
    movsd  %xmm0, F_FL4(%rbp)

    /* --- right conserved vector and physical flux --- */
    movsd  F_R0(%rbp), %xmm0
    movsd  %xmm0, F_UR0(%rbp)
    mulsd  F_R1(%rbp), %xmm0
    movsd  %xmm0, F_UR1(%rbp)
    movsd  %xmm0, F_FR0(%rbp)
    movsd  F_R0(%rbp), %xmm0
    mulsd  F_R2(%rbp), %xmm0
    movsd  %xmm0, F_UR2(%rbp)
    mulsd  F_R1(%rbp), %xmm0
    movsd  %xmm0, F_FR2(%rbp)
    movsd  F_R0(%rbp), %xmm0
    mulsd  F_R3(%rbp), %xmm0
    movsd  %xmm0, F_UR3(%rbp)
    mulsd  F_R1(%rbp), %xmm0
    movsd  %xmm0, F_FR3(%rbp)
    movsd  F_R1(%rbp), %xmm0
    mulsd  %xmm0, %xmm0
    movsd  F_R2(%rbp), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    movsd  F_R3(%rbp), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    mulsd  F_R0(%rbp), %xmm0
    mulsd  .Lc0_5(%rip), %xmm0
    addsd  F_R6(%rbp), %xmm0
    movsd  %xmm0, F_UR4(%rbp)
    movsd  F_UR1(%rbp), %xmm0
    mulsd  F_R1(%rbp), %xmm0
    addsd  F_R4(%rbp), %xmm0
    movsd  %xmm0, F_FR1(%rbp)
    movsd  F_UR4(%rbp), %xmm0
    addsd  F_R4(%rbp), %xmm0
    mulsd  F_R1(%rbp), %xmm0
    movsd  %xmm0, F_FR4(%rbp)

    /* --- wave speeds --- */
    movsd  F_L5(%rbp), %xmm0
    mulsd  F_L4(%rbp), %xmm0
    divsd  F_L0(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0              /* cL */
    movsd  F_R5(%rbp), %xmm1
    mulsd  F_R4(%rbp), %xmm1
    divsd  F_R0(%rbp), %xmm1
    sqrtsd %xmm1, %xmm1              /* cR */
    movsd  F_L1(%rbp), %xmm2
    movsd  F_R1(%rbp), %xmm3
    movapd %xmm2, %xmm4
    subsd  %xmm0, %xmm4              /* uL - cL */
    movapd %xmm3, %xmm5
    subsd  %xmm1, %xmm5              /* uR - cR */
    minsd  %xmm5, %xmm4
    movsd  %xmm4, F_SL(%rbp)         /* SL */
    movapd %xmm2, %xmm4
    addsd  %xmm0, %xmm4              /* uL + cL */
    movapd %xmm3, %xmm5
    addsd  %xmm1, %xmm5              /* uR + cR */
    maxsd  %xmm5, %xmm4
    movsd  %xmm4, F_SR(%rbp)         /* SR */

    /* --- solver dispatch --- */
    cmpq   $0, F_hybrid(%rbp)
    jne .Lhyb
.Lstd:
    movsd  F_SL(%rbp), %xmm0
    comisd .Lc0(%rip), %xmm0
    jae .LuseFL                      /* SL >= 0 -> left flux */
    movsd  F_SR(%rbp), %xmm0
    comisd .Lc0(%rip), %xmm0
    jb .LuseFR                       /* SR < 0 -> right flux */
.Lhllc:
    /* mL = rhoL*(SL-uL), mR = rhoR*(SR-uR) */
    movsd  F_SL(%rbp), %xmm0
    subsd  F_L1(%rbp), %xmm0
    mulsd  F_L0(%rbp), %xmm0         /* mL */
    movsd  F_SR(%rbp), %xmm1
    subsd  F_R1(%rbp), %xmm1
    mulsd  F_R0(%rbp), %xmm1         /* mR */
    /* qs = (mR*uR - mL*uL + pL - pR)/(mR - mL) */
    movapd %xmm1, %xmm2
    mulsd  F_R1(%rbp), %xmm2         /* mR*uR */
    movapd %xmm0, %xmm3
    mulsd  F_L1(%rbp), %xmm3         /* mL*uL */
    subsd  %xmm3, %xmm2
    addsd  F_L4(%rbp), %xmm2
    subsd  F_R4(%rbp), %xmm2
    movapd %xmm1, %xmm3
    subsd  %xmm0, %xmm3              /* mR - mL */
    divsd  %xmm3, %xmm2              /* qs */
    /* ps = mL*(qs-uL) + pL */
    movapd %xmm2, %xmm3
    subsd  F_L1(%rbp), %xmm3
    mulsd  %xmm0, %xmm3
    addsd  F_L4(%rbp), %xmm3         /* ps */
    comisd .Lc0(%rip), %xmm2
    jae .LhllcL                      /* qs >= 0 -> left */
    /* right star branch */
    movsd  F_SR(%rbp), %xmm0         /* S */
    movapd %xmm0, %xmm4
    subsd  F_R1(%rbp), %xmm4         /* k = S - uR */
    movapd %xmm0, %xmm5
    subsd  %xmm2, %xmm5              /* d = S - qs */
    movsd  F_R0(%rbp), %xmm6
    mulsd  %xmm4, %xmm6
    divsd  %xmm5, %xmm6              /* t0 = rho*k/d */
    movapd %xmm6, %xmm7
    subsd  F_R0(%rbp), %xmm7
    mulsd  %xmm0, %xmm7
    addsd  F_FR0(%rbp), %xmm7
    movsd  %xmm7, (%r9)
    movapd %xmm6, %xmm7
    mulsd  %xmm2, %xmm7              /* t0*qs */
    subsd  F_UR1(%rbp), %xmm7
    mulsd  %xmm0, %xmm7
    addsd  F_FR1(%rbp), %xmm7
    movsd  %xmm7, 8(%r9)
    movsd  F_R2(%rbp), %xmm7
    mulsd  %xmm6, %xmm7              /* vR*t0 */
    subsd  F_UR2(%rbp), %xmm7
    mulsd  %xmm0, %xmm7
    addsd  F_FR2(%rbp), %xmm7
    movsd  %xmm7, 16(%r9)
    movsd  F_R3(%rbp), %xmm7
    mulsd  %xmm6, %xmm7
    subsd  F_UR3(%rbp), %xmm7
    mulsd  %xmm0, %xmm7
    addsd  F_FR3(%rbp), %xmm7
    movsd  %xmm7, 24(%r9)
    movsd  F_UR4(%rbp), %xmm1
    mulsd  %xmm4, %xmm1              /* E*k */
    movapd %xmm3, %xmm7
    mulsd  %xmm2, %xmm7              /* ps*qs */
    addsd  %xmm7, %xmm1
    movsd  F_R4(%rbp), %xmm7
    mulsd  F_R1(%rbp), %xmm7         /* pR*uR */
    subsd  %xmm7, %xmm1
    divsd  %xmm5, %xmm1              /* t4 */
    movapd %xmm1, %xmm7
    subsd  F_UR4(%rbp), %xmm7
    mulsd  %xmm0, %xmm7
    addsd  F_FR4(%rbp), %xmm7
    movsd  %xmm7, 32(%r9)
    jmp .Lvisc
.LhllcL:
    /* left star branch */
    movsd  F_SL(%rbp), %xmm0         /* S */
    movapd %xmm0, %xmm4
    subsd  F_L1(%rbp), %xmm4         /* k = S - uL */
    movapd %xmm0, %xmm5
    subsd  %xmm2, %xmm5              /* d = S - qs */
    movsd  F_L0(%rbp), %xmm6
    mulsd  %xmm4, %xmm6
    divsd  %xmm5, %xmm6              /* t0 = rho*k/d */
    movapd %xmm6, %xmm7
    subsd  F_L0(%rbp), %xmm7
    mulsd  %xmm0, %xmm7
    addsd  F_FL0(%rbp), %xmm7
    movsd  %xmm7, (%r9)
    movapd %xmm6, %xmm7
    mulsd  %xmm2, %xmm7
    subsd  F_UL1(%rbp), %xmm7
    mulsd  %xmm0, %xmm7
    addsd  F_FL1(%rbp), %xmm7
    movsd  %xmm7, 8(%r9)
    movsd  F_L2(%rbp), %xmm7
    mulsd  %xmm6, %xmm7
    subsd  F_UL2(%rbp), %xmm7
    mulsd  %xmm0, %xmm7
    addsd  F_FL2(%rbp), %xmm7
    movsd  %xmm7, 16(%r9)
    movsd  F_L3(%rbp), %xmm7
    mulsd  %xmm6, %xmm7
    subsd  F_UL3(%rbp), %xmm7
    mulsd  %xmm0, %xmm7
    addsd  F_FL3(%rbp), %xmm7
    movsd  %xmm7, 24(%r9)
    movsd  F_UL4(%rbp), %xmm1
    mulsd  %xmm4, %xmm1
    movapd %xmm3, %xmm7
    mulsd  %xmm2, %xmm7
    addsd  %xmm7, %xmm1
    movsd  F_L4(%rbp), %xmm7
    mulsd  F_L1(%rbp), %xmm7
    subsd  %xmm7, %xmm1
    divsd  %xmm5, %xmm1
    movapd %xmm1, %xmm7
    subsd  F_UL4(%rbp), %xmm7
    mulsd  %xmm0, %xmm7
    addsd  F_FL4(%rbp), %xmm7
    movsd  %xmm7, 32(%r9)
    jmp .Lvisc
.Lhyb:
    mov    (%r14,%r15,8), %rax      /* shock[f]   (flag of cell f-1) */
    orq    8(%r14,%r15,8), %rax     /* shock[f+1] (flag of cell f)   */
    jz .Lstd
    movsd  F_SL(%rbp), %xmm0
    comisd .Lc0(%rip), %xmm0
    ja .LuseFL                       /* SL > 0 */
    movsd  F_SR(%rbp), %xmm0
    comisd .Lc0(%rip), %xmm0
    jb .LuseFR                       /* SR < 0 */
    jmp .Lhllavg
.LuseFL:
    movsd  F_FL0(%rbp), %xmm0
    movsd  %xmm0, (%r9)
    movsd  F_FL1(%rbp), %xmm0
    movsd  %xmm0, 8(%r9)
    movsd  F_FL2(%rbp), %xmm0
    movsd  %xmm0, 16(%r9)
    movsd  F_FL3(%rbp), %xmm0
    movsd  %xmm0, 24(%r9)
    movsd  F_FL4(%rbp), %xmm0
    movsd  %xmm0, 32(%r9)
    jmp .Lvisc
.LuseFR:
    movsd  F_FR0(%rbp), %xmm0
    movsd  %xmm0, (%r9)
    movsd  F_FR1(%rbp), %xmm0
    movsd  %xmm0, 8(%r9)
    movsd  F_FR2(%rbp), %xmm0
    movsd  %xmm0, 16(%r9)
    movsd  F_FR3(%rbp), %xmm0
    movsd  %xmm0, 24(%r9)
    movsd  F_FR4(%rbp), %xmm0
    movsd  %xmm0, 32(%r9)
    jmp .Lvisc
.Lhllavg:
    movsd  F_SR(%rbp), %xmm0
    mulsd  F_SL(%rbp), %xmm0         /* SR*SL */
    movsd  F_SR(%rbp), %xmm5
    subsd  F_SL(%rbp), %xmm5         /* SR - SL */
    movsd  F_FL0(%rbp), %xmm1
    mulsd  F_SR(%rbp), %xmm1
    movsd  F_FR0(%rbp), %xmm2
    mulsd  F_SL(%rbp), %xmm2
    subsd  %xmm2, %xmm1
    movsd  F_UR0(%rbp), %xmm2
    subsd  F_UL0(%rbp), %xmm2
    mulsd  %xmm0, %xmm2
    addsd  %xmm2, %xmm1
    divsd  %xmm5, %xmm1
    movsd  %xmm1, (%r9)
    movsd  F_FL1(%rbp), %xmm1
    mulsd  F_SR(%rbp), %xmm1
    movsd  F_FR1(%rbp), %xmm2
    mulsd  F_SL(%rbp), %xmm2
    subsd  %xmm2, %xmm1
    movsd  F_UR1(%rbp), %xmm2
    subsd  F_UL1(%rbp), %xmm2
    mulsd  %xmm0, %xmm2
    addsd  %xmm2, %xmm1
    divsd  %xmm5, %xmm1
    movsd  %xmm1, 8(%r9)
    movsd  F_FL2(%rbp), %xmm1
    mulsd  F_SR(%rbp), %xmm1
    movsd  F_FR2(%rbp), %xmm2
    mulsd  F_SL(%rbp), %xmm2
    subsd  %xmm2, %xmm1
    movsd  F_UR2(%rbp), %xmm2
    subsd  F_UL2(%rbp), %xmm2
    mulsd  %xmm0, %xmm2
    addsd  %xmm2, %xmm1
    divsd  %xmm5, %xmm1
    movsd  %xmm1, 16(%r9)
    movsd  F_FL3(%rbp), %xmm1
    mulsd  F_SR(%rbp), %xmm1
    movsd  F_FR3(%rbp), %xmm2
    mulsd  F_SL(%rbp), %xmm2
    subsd  %xmm2, %xmm1
    movsd  F_UR3(%rbp), %xmm2
    subsd  F_UL3(%rbp), %xmm2
    mulsd  %xmm0, %xmm2
    addsd  %xmm2, %xmm1
    divsd  %xmm5, %xmm1
    movsd  %xmm1, 24(%r9)
    movsd  F_FL4(%rbp), %xmm1
    mulsd  F_SR(%rbp), %xmm1
    movsd  F_FR4(%rbp), %xmm2
    mulsd  F_SL(%rbp), %xmm2
    subsd  %xmm2, %xmm1
    movsd  F_UR4(%rbp), %xmm2
    subsd  F_UL4(%rbp), %xmm2
    mulsd  %xmm0, %xmm2
    addsd  %xmm2, %xmm1
    divsd  %xmm5, %xmm1
    movsd  %xmm1, 32(%r9)
    /* fall through */
.Lzeroflux:
    movsd  .Lc0(%rip), %xmm0
    movsd  %xmm0, (%r9)
    movsd  %xmm0, 8(%r9)
    movsd  %xmm0, 16(%r9)
    movsd  %xmm0, 24(%r9)
    movsd  %xmm0, 32(%r9)
.Lvisc:
    cmpq   $0, F_cvisc(%rbp)
    je .Lnext
    /* recompute cell bases: rax = cell f-1, rcx = cell f */
    mov    %r15, %rax
    imul   $56, %rax, %rax
    add    %r12, %rax
    add    $112, %rax
    mov    %rax, %rcx
    add    $56, %rcx
    /* nu = cvisc * max(uA - uB, 0) */
    movsd  8(%rax), %xmm0
    subsd  8(%rcx), %xmm0
    maxsd  .Lc0(%rip), %xmm0
    mulsd  F_cvisc(%rbp), %xmm0
    /* mass */
    movsd  (%rax), %xmm1
    subsd  (%rcx), %xmm1
    mulsd  %xmm0, %xmm1
    addsd  (%r9), %xmm1
    movsd  %xmm1, (%r9)
    /* x-momentum */
    movsd  8(%rax), %xmm1
    mulsd  (%rax), %xmm1
    movsd  8(%rcx), %xmm2
    mulsd  (%rcx), %xmm2
    subsd  %xmm2, %xmm1
    mulsd  %xmm0, %xmm1
    addsd  8(%r9), %xmm1
    movsd  %xmm1, 8(%r9)
    /* y-momentum */
    movsd  16(%rax), %xmm1
    mulsd  (%rax), %xmm1
    movsd  16(%rcx), %xmm2
    mulsd  (%rcx), %xmm2
    subsd  %xmm2, %xmm1
    mulsd  %xmm0, %xmm1
    addsd  16(%r9), %xmm1
    movsd  %xmm1, 16(%r9)
    /* z-momentum */
    movsd  24(%rax), %xmm1
    mulsd  (%rax), %xmm1
    movsd  24(%rcx), %xmm2
    mulsd  (%rcx), %xmm2
    subsd  %xmm2, %xmm1
    mulsd  %xmm0, %xmm1
    addsd  24(%r9), %xmm1
    movsd  %xmm1, 24(%r9)
    /* energy */
    movsd  8(%rax), %xmm1
    mulsd  %xmm1, %xmm1
    movsd  16(%rax), %xmm2
    mulsd  %xmm2, %xmm2
    addsd  %xmm2, %xmm1
    movsd  24(%rax), %xmm2
    mulsd  %xmm2, %xmm2
    addsd  %xmm2, %xmm1
    mulsd  (%rax), %xmm1
    mulsd  .Lc0_5(%rip), %xmm1
    addsd  48(%rax), %xmm1           /* EA */
    movsd  8(%rcx), %xmm2
    mulsd  %xmm2, %xmm2
    movsd  16(%rcx), %xmm3
    mulsd  %xmm3, %xmm3
    addsd  %xmm3, %xmm2
    movsd  24(%rcx), %xmm3
    mulsd  %xmm3, %xmm3
    addsd  %xmm3, %xmm2
    mulsd  (%rcx), %xmm2
    mulsd  .Lc0_5(%rip), %xmm2
    addsd  48(%rcx), %xmm2           /* EB */
    subsd  %xmm2, %xmm1
    mulsd  %xmm0, %xmm1
    addsd  32(%r9), %xmm1
    movsd  %xmm1, 32(%r9)
.Lnext:
    addq   $1, %r15
    cmp    %rbx, %r15
    jle .Lface

    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    mov    %rbp, %rsp
    pop    %rbp
    ret
    .size ni_faceflux, .-ni_faceflux
