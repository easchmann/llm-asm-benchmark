/* ni_faceflux.S - x86-64 assembly implementation of ni_faceflux */
#include <sys/asm.h>

/* Stack frame offsets (relative to %rbp, negative) */
.equ PREVP, -56          /* prevp[7] at -56 .. -8 */
.equ QM, -112            /* qm[7] at -112 .. -64 */
.equ QP, -176            /* qp[7] at -176 .. -128 */
.equ F_VAL, -184         /* flattening factor f */
.equ SMALLDENS, -192     /* smalldens */
.equ SMALLPRES, -200     /* smallpres */
.equ TINY_VAL, -208      /* tiny */
.equ CVISC, -216         /* cvisc */
.equ ABS_MASK, -224      /* absolute value mask (low 64 bits) */
.equ TAU, -232           /* tau temporary */
.equ B1, -240            /* b1 temporary */
.equ B2, -248            /* b2 temporary */
.equ B3, -256            /* b3 temporary */
.equ CP1, -264           /* cp1..cp3, cm1..cm3 (6 doubles) */
.equ CP2, -272
.equ CP3, -280
.equ CM1, -288
.equ CM2, -296
.equ CM3, -304
.equ UP, -312            /* up temporary */
.equ UM, -320            /* um temporary */
.equ W1, -328            /* w1,w2,w3,sum temporaries */
.equ W2, -336
.equ W3, -344
.equ SUM, -352
.equ SL, -360            /* Riemann temporaries */
.equ SR, -368
.equ AL, -376
.equ AR, -384
.equ CONTACT, -392
.equ PSTAR, -400
.equ NUMER, -408
.equ DENOM, -416
.equ M_MIN, -424
.equ UL0, -432           /* ul[5] */
.equ UL1, -440
.equ UL2, -448
.equ UL3, -456
.equ UL4, -464
.equ UR0, -472           /* ur[5] */
.equ UR1, -480
.equ UR2, -488
.equ UR3, -496
.equ UR4, -504
.equ FL0, -512           /* fl[5] */
.equ FL1, -520
.equ FL2, -528
.equ FL3, -536
.equ FL4, -544
.equ FR0, -552           /* fr[5] */
.equ FR1, -560
.equ FR2, -568
.equ FR3, -576
.equ FR4, -584
.equ US0, -592           /* us[5] */
.equ US1, -600
.equ US2, -608
.equ US3, -616
.equ US4, -624
.equ UA0, -632           /* ua[5] for viscosity */
.equ UA1, -640
.equ UA2, -648
.equ UA3, -656
.equ UA4, -664
.equ UB0, -672           /* ub[5] */
.equ UB1, -680
.equ UB2, -688
.equ UB3, -696
.equ UB4, -704
.equ STACK_SIZE, 704     /* total stack allocation (aligned to 16 bytes) */

.section .text
.global ni_faceflux
.type ni_faceflux, @function
ni_faceflux:
    /* Prologue */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $STACK_SIZE, %rsp

    /* Save arguments */
    movq    %rdi, %r12                /* n */
    movq    %rsi, %r13                /* q */
    movq    %rdx, %r14                /* shock */
    movq    %rcx, %rbx                /* hybrid */
    movq    %r8, %r15                 /* flux */
    movsd   %xmm0, TINY_VAL(%rbp)     /* tiny */
    movsd   %xmm1, SMALLDENS(%rbp)    /* smalldens */
    movsd   %xmm2, SMALLPRES(%rbp)    /* smallpres */
    movsd   %xmm3, CVISC(%rbp)        /* cvisc */

    /* Load absolute value mask into xmm15 */
    movq    $0x7fffffffffffffff, %rax
    movq    %rax, ABS_MASK(%rbp)
    movsd   ABS_MASK(%rbp), %xmm15

    /* Initialize loop counter c = -1 */
    movq    $-1, %r9                  /* c */

.Lloop_start:
    /* ---------- flattening(q, c) ---------- */
    /* Compute base pointer for cell c: &Q(c,0) = q + 7*(c+3)*8 */
    movq    %r9, %rax                 /* c */
    leaq    (%rax,%rax,2), %rax       /* 3*c */
    leaq    (%rax,%rax), %rax         /* 6*c */
    addq    %r9, %rax                 /* 7*c */
    addq    $21, %rax                 /* 7*c+21 = 7*(c+3) */
    leaq    (%r13,%rax,8), %r10       /* %r10 = &Q(c,0) */

    /* Load Q(c, GAMC), Q(c, PRES), Q(c, VELX) */
    movsd   40(%r10), %xmm4           /* GAMC (index 5) */
    movsd   32(%r10), %xmm5           /* PRES (index 4) */
    movsd   8(%r10), %xmm6            /* VELX (index 1) */

    /* Q(c+1, VELX) and Q(c+1, PRES) */
    movsd   64(%r10), %xmm7           /* Q(c+1, VELX) */
    movsd   88(%r10), %xmm8           /* Q(c+1, PRES) */

    /* Q(c-1, PRES) */
    movsd   -24(%r10), %xmm9          /* Q(c-1, PRES) */

    /* Q(c-2, PRES) and Q(c+2, PRES) */
    movsd   -80(%r10), %xmm10         /* Q(c-2, PRES) */
    movsd   144(%r10), %xmm11         /* Q(c+2, PRES) */

    /* dp = Q(c+1,PRES) - Q(c-1,PRES) */
    movsd   %xmm8, %xmm12
    subsd   %xmm9, %xmm12             /* %xmm12 = dp */
    /* dp2 = Q(c+2,PRES) - Q(c-2,PRES) */
    movsd   %xmm11, %xmm13
    subsd   %xmm10, %xmm13            /* %xmm13 = dp2 */

    /* Absolute values */
    movsd   %xmm12, %xmm0
    andpd   %xmm15, %xmm0             /* |dp| */
    movsd   %xmm13, %xmm1
    andpd   %xmm15, %xmm1             /* |dp2| */

    /* b = dp / (dp2 > 1e-99 ? dp2 : 1e-99) */
    movsd   .L1e_99(%rip), %xmm2
    maxsd   %xmm2, %xmm1              /* denom = max(|dp2|, 1e-99) */
    divsd   %xmm1, %xmm0              /* %xmm0 = b */

    /* z = dp / (Q(c,GAMC) * Q(c,PRES)) */
    mulsd   %xmm5, %xmm4              /* %xmm4 = GAMC * PRES */
    divsd   %xmm4, %xmm12             /* %xmm12 = z */

    /* a = (0.85 - b) / 0.10 */
    movsd   .L0_85(%rip), %xmm1
    subsd   %xmm0, %xmm1
    movsd   .L0_10(%rip), %xmm2
    divsd   %xmm2, %xmm1              /* %xmm1 = a */
    /* clamp a to [0,1] */
    movsd   .L0_0(%rip), %xmm2
    maxsd   %xmm2, %xmm1
    movsd   .L1_0(%rip), %xmm2
    minsd   %xmm2, %xmm1              /* %xmm1 = a clamped */

    /* f = 1.0 */
    movsd   .L1_0(%rip), %xmm0        /* f = 1.0 */

    /* if (Q(c+1, VELX) < Q(c, VELX)) */
    ucomisd %xmm6, %xmm7              /* compare Q(c,VELX) and Q(c+1,VELX) */
    jae     .Lflatten_done            /* if Q(c+1) >= Q(c), skip */
    /* fz = (0.75 - z) / 0.50 */
    movsd   .L0_75(%rip), %xmm2
    subsd   %xmm12, %xmm2
    movsd   .L0_50(%rip), %xmm3
    divsd   %xmm3, %xmm2              /* %xmm2 = fz */
    /* clamp fz to [0,1] */
    movsd   .L0_0(%rip), %xmm3
    maxsd   %xmm3, %xmm2
    movsd   .L1_0(%rip), %xmm3
    minsd   %xmm3, %xmm2
    /* f = max(a, fz) */
    maxsd   %xmm1, %xmm2
    movsd   %xmm2, %xmm0              /* f = max(a, fz) */
.Lflatten_done:
    /* Store f to stack */
    movsd   %xmm0, F_VAL(%rbp)

    /* ---------- reconstruct(q, c, f, smalldens, smallpres, qm, qp) ---------- */
    /* Load f, smalldens, smallpres */
    movsd   F_VAL(%rbp), %xmm12       /* f */
    movsd   SMALLDENS(%rbp), %xmm13   /* smalldens */
    movsd   SMALLPRES(%rbp), %xmm14   /* smallpres */

    /* Loop v from 0 to 6 */
    xorl    %eax, %eax                /* v = 0 */
.Lreconstruct_loop:
    /* Load s0..s4 for this v */
    /* Offsets from %r10: s0: -112, s1: -56, s2: 0, s3: 56, s4: 112 (bytes) */
    movsd   -112(%r10,%rax,8), %xmm0  /* s0 */
    movsd   -56(%r10,%rax,8), %xmm1   /* s1 */
    movsd   (%r10,%rax,8), %xmm2      /* s2 */
    movsd   56(%r10,%rax,8), %xmm3    /* s3 */
    movsd   112(%r10,%rax,8), %xmm4   /* s4 */

    /* cp1 = (2*s0 - 7*s1 + 11*s2)/6 */
    movsd   %xmm0, %xmm5
    mulsd   .L2_0(%rip), %xmm5
    movsd   %xmm1, %xmm6
    mulsd   .L7_0(%rip), %xmm6
    movsd   %xmm2, %xmm7
    mulsd   .L11_0(%rip), %xmm7
    addsd   %xmm7, %xmm5
    subsd   %xmm6, %xmm5
    divsd   .L6_0(%rip), %xmm5        /* cp1 */
    movsd   %xmm5, CP1(%rbp)

    /* cp2 = (-s1 + 5*s2 + 2*s3)/6 */
    movsd   %xmm1, %xmm6
    mulsd   .Lm1_0(%rip), %xmm6
    movsd   %xmm2, %xmm7
    mulsd   .L5_0(%rip), %xmm7
    movsd   %xmm3, %xmm8
    mulsd   .L2_0(%rip), %xmm8
    addsd   %xmm7, %xmm6
    addsd   %xmm8, %xmm6
    divsd   .L6_0(%rip), %xmm6        /* cp2 */
    movsd   %xmm6, CP2(%rbp)

    /* cp3 = (2*s2 + 5*s3 - s4)/6 */
    movsd   %xmm2, %xmm7
    mulsd   .L2_0(%rip), %xmm7
    movsd   %xmm3, %xmm8
    mulsd   .L5_0(%rip), %xmm8
    movsd   %xmm4, %xmm9
    mulsd   .Lm1_0(%rip), %xmm9
    addsd   %xmm8, %xmm7
    addsd   %xmm9, %xmm7
    divsd   .L6_0(%rip), %xmm7        /* cp3 */
    movsd   %xmm7, CP3(%rbp)

    /* cm1 = (-s0 + 5*s1 + 2*s2)/6 */
    movsd   %xmm0, %xmm8
    mulsd   .Lm1_0(%rip), %xmm8
    movsd   %xmm1, %xmm9
    mulsd   .L5_0(%rip), %xmm9
    movsd   %xmm2, %xmm10
    mulsd   .L2_0(%rip), %xmm10
    addsd   %xmm9, %xmm8
    addsd   %xmm10, %xmm8
    divsd   .L6_0(%rip), %xmm8        /* cm1 */
    movsd   %xmm8, CM1(%rbp)

    /* cm2 = (2*s1 + 5*s2 - s3)/6 */
    movsd   %xmm1, %xmm9
    mulsd   .L2_0(%rip), %xmm9
    movsd   %xmm2, %xmm10
    mulsd   .L5_0(%rip), %xmm10
    movsd   %xmm3, %xmm11
    mulsd   .Lm1_0(%rip), %xmm11
    addsd   %xmm10, %xmm9
    addsd   %xmm11, %xmm9
    divsd   .L6_0(%rip), %xmm9        /* cm2 */
    movsd   %xmm9, CM2(%rbp)

    /* cm3 = (11*s2 - 7*s3 + 2*s4)/6 */
    movsd   %xmm2, %xmm10
    mulsd   .L11_0(%rip), %xmm10
    movsd   %xmm3, %xmm11
    mulsd   .L7_0(%rip), %xmm11
    mulsd   .Lm1_0(%rip), %xmm11      /* -7*s3 */
    movsd   %xmm4, %xmm12
    mulsd   .L2_0(%rip), %xmm12
    addsd   %xmm11, %xmm10
    addsd   %xmm12, %xmm10
    divsd   .L6_0(%rip), %xmm10       /* cm3 */
    movsd   %xmm10, CM3(%rbp)

    /* Smoothness indicators */
    /* b1: t = s0 - 2*s1 + s2; u = s0 - 4*s1 + 3*s2 */
    movsd   %xmm0, %xmm11
    movsd   %xmm1, %xmm12
    mulsd   .L2_0(%rip), %xmm12
    subsd   %xmm12, %xmm11
    addsd   %xmm2, %xmm11             /* t */
    movsd   %xmm0, %xmm12
    movsd   %xmm1, %xmm13
    mulsd   .L4_0(%rip), %xmm13
    subsd   %xmm13, %xmm12
    movsd   %xmm2, %xmm13
    mulsd   .L3_0(%rip), %xmm13
    addsd   %xmm13, %xmm12            /* u */
    mulsd   %xmm11, %xmm11
    mulsd   %xmm12, %xmm12
    mulsd   .L13_12(%rip), %xmm11
    mulsd   .L0_25(%rip), %xmm12
    addsd   %xmm12, %xmm11            /* b1 */
    movsd   %xmm11, B1(%rbp)

    /* b2: t = s1 - 2*s2 + s3; u = s1 - s3 */
    movsd   %xmm1, %xmm12
    movsd   %xmm2, %xmm13
    mulsd   .L2_0(%rip), %xmm13
    subsd   %xmm13, %xmm12
    addsd   %xmm3, %xmm12             /* t */
    movsd   %xmm1, %xmm13
    subsd   %xmm3, %xmm13             /* u */
    mulsd   %xmm12, %xmm12
    mulsd   %xmm13, %xmm13
    mulsd   .L13_12(%rip), %xmm12
    mulsd   .L0_25(%rip), %xmm13
    addsd   %xmm13, %xmm12            /* b2 */
    movsd   %xmm12, B2(%rbp)

    /* b3: t = s2 - 2*s3 + s4; u = 3*s2 - 4*s3 + s4 */
    movsd   %xmm2, %xmm13
    movsd   %xmm3, %xmm14
    mulsd   .L2_0(%rip), %xmm14
    subsd   %xmm14, %xmm13
    addsd   %xmm4, %xmm13             /* t */
    movsd   %xmm2, %xmm14
    mulsd   .L3_0(%rip), %xmm14
    movsd   %xmm3, %xmm11
    mulsd   .L4_0(%rip), %xmm11
    subsd   %xmm11, %xmm14
    addsd   %xmm4, %xmm14             /* u */
    mulsd   %xmm13, %xmm13
    mulsd   %xmm14, %xmm14
    mulsd   .L13_12(%rip), %xmm13
    mulsd   .L0_25(%rip), %xmm14
    addsd   %xmm14, %xmm13            /* b3 */
    movsd   %xmm13, B3(%rbp)

    /* tau = |b1 - b3| */
    movsd   B1(%rbp), %xmm11
    movsd   B3(%rbp), %xmm12
    subsd   %xmm12, %xmm11
    andpd   %xmm15, %xmm11            /* tau */
    movsd   %xmm11, TAU(%rbp)

    /* b1 = 1 + tau/(b1+1e-36) */
    movsd   B1(%rbp), %xmm12
    addsd   .L1e_36(%rip), %xmm12
    movsd   TAU(%rbp), %xmm11
    divsd   %xmm12, %xmm11
    addsd   .L1_0(%rip), %xmm11
    movsd   %xmm11, B1(%rbp)

    /* b2 = 1 + tau/(b2+1e-36) */
    movsd   B2(%rbp), %xmm12
    addsd   .L1e_36(%rip), %xmm12
    movsd   TAU(%rbp), %xmm11
    divsd   %xmm12, %xmm11
    addsd   .L1_0(%rip), %xmm11
    movsd   %xmm11, B2(%rbp)

    /* b3 = 1 + tau/(b3+1e-36) */
    movsd   B3(%rbp), %xmm12
    addsd   .L1e_36(%rip), %xmm12
    movsd   TAU(%rbp), %xmm11
    divsd   %xmm12, %xmm11
    addsd   .L1_0(%rip), %xmm11
    movsd   %xmm11, B3(%rbp)

    /* up = (0.1*b1*cp1 + 0.6*b2*cp2 + 0.3*b3*cp3) / (0.1*b1 + 0.6*b2 + 0.3*b3) */
    movsd   B1(%rbp), %xmm11
    mulsd   .L0_1(%rip), %xmm11       /* 0.1*b1 */
    movsd   CP1(%rbp), %xmm12
    mulsd   %xmm11, %xmm12            /* w1*cp1 */
    movsd   B2(%rbp), %xmm13
    mulsd   .L0_6(%rip), %xmm13       /* 0.6*b2 */
    movsd   CP2(%rbp), %xmm14
    mulsd   %xmm13, %xmm14            /* w2*cp2 */
    movsd   B3(%rbp), %xmm0
    mulsd   .L0_3(%rip), %xmm0        /* 0.3*b3 */
    movsd   CP3(%rbp), %xmm1
    mulsd   %xmm0, %xmm1              /* w3*cp3 */
    addsd   %xmm14, %xmm12
    addsd   %xmm1, %xmm12             /* numerator up */
    movsd   %xmm11, %xmm13
    addsd   %xmm13, %xmm11
    addsd   %xmm0, %xmm11             /* sum = w1+w2+w3 */
    divsd   %xmm11, %xmm12            /* up */
    movsd   %xmm12, UP(%rbp)

    /* um = (0.3*b1*cm1 + 0.6*b2*cm2 + 0.1*b3*cm3) / (0.3*b1 + 0.6*b2 + 0.1*b3) */
    movsd   B1(%rbp), %xmm11
    mulsd   .L0_3(%rip), %xmm11       /* 0.3*b1 */
    movsd   CM1(%rbp), %xmm12
    mulsd   %xmm11, %xmm12            /* w1*cm1 */
    movsd   B2(%rbp), %xmm13
    mulsd   .L0_6(%rip), %xmm13       /* 0.6*b2 */
    movsd   CM2(%rbp), %xmm14
    mulsd   %xmm13, %xmm14            /* w2*cm2 */
    movsd   B3(%rbp), %xmm0
    mulsd   .L0_1(%rip), %xmm0        /* 0.1*b3 */
    movsd   CM3(%rbp), %xmm1
    mulsd   %xmm0, %xmm1              /* w3*cm3 */
    addsd   %xmm14, %xmm12
    addsd   %xmm1, %xmm12             /* numerator um */
    movsd   %xmm11, %xmm13
    addsd   %xmm13, %xmm11
    addsd   %xmm0, %xmm11             /* sum = w1+w2+w3 */
    divsd   %xmm11, %xmm12            /* um */
    movsd   %xmm12, UM(%rbp)

    /* um = f * um + (1-f) * s2; up = f * up + (1-f) * s2 */
    movsd   F_VAL(%rbp), %xmm11       /* f */
    movsd   .L1_0(%rip), %xmm12
    subsd   %xmm11, %xmm12            /* 1-f */
    movsd   UM(%rbp), %xmm13
    mulsd   %xmm11, %xmm13
    mulsd   %xmm12, %xmm2
    addsd   %xmm2, %xmm13             /* um new */
    movsd   UP(%rbp), %xmm14
    mulsd   %xmm11, %xmm14
    mulsd   %xmm12, %xmm2
    addsd   %xmm2, %xmm14             /* up new */

    /* if ((up - s2) * (s2 - um) <= 0) { um = s2; up = s2; } */
    movsd   %xmm14, %xmm0             /* up */
    subsd   %xmm2, %xmm0              /* up - s2 */
    movsd   %xmm2, %xmm1
    subsd   %xmm13, %xmm1             /* s2 - um */
    mulsd   %xmm1, %xmm0
    ucomisd .L0_0(%rip), %xmm0
    ja      .Lno_clamp                /* if >0, skip clamp */
    movsd   %xmm2, %xmm13             /* um = s2 */
    movsd   %xmm2, %xmm14             /* up = s2 */
.Lno_clamp:
    /* Store um, up to qm, qp */
    movsd   %xmm13, QM(%rbp,%rax,8)   /* qm[v] = um */
    movsd   %xmm14, QP(%rbp,%rax,8)   /* qp[v] = up */

    /* Next v */
    addq    $1, %rax
    cmpq    $7, %rax
    jl      .Lreconstruct_loop

    /* Apply density and pressure floors */
    /* qm[DENS] = max(qm[DENS], smalldens) */
    movsd   QM(%rbp), %xmm0
    maxsd   %xmm13, %xmm0
    movsd   %xmm0, QM(%rbp)
    /* qm[PRES] = max(qm[PRES], smallpres) */
    movsd   QM+32(%rbp), %xmm0        /* PRES is index 4 */
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, QM+32(%rbp)
    /* qp[DENS] = max(qp[DENS], smalldens) */
    movsd   QP(%rbp), %xmm0
    maxsd   %xmm13, %xmm0
    movsd   %xmm0, QP(%rbp)
    /* qp[PRES] = max(qp[PRES], smallpres) */
    movsd   QP+32(%rbp), %xmm0
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, QP+32(%rbp)

    /* If c >= 0, compute flux */
    testq   %r9, %r9
    jl      .Lskip_riemann

    /* ---------- riemann(prevp, qm, hll, tiny, F) ---------- */
    /* hll = hybrid && (shock[c] || shock[c+1]) */
    testq   %rbx, %rbx                /* hybrid */
    jz      .Lhll_false
    movq    (%r14,%r9,8), %rax        /* shock[c] (cell c-1) */
    testq   %rax, %rax
    jnz     .Lhll_true
    movq    8(%r14,%r9,8), %rax       /* shock[c+1] (cell c) */
    testq   %rax, %rax
    jnz     .Lhll_true
.Lhll_false:
    movq    $0, %r11                  /* hll = 0 */
    jmp     .Lhll_done
.Lhll_true:
    movq    $1, %r11                  /* hll = 1 */
.Lhll_done:

    /* Riemann solver inlined */
    /* m = min(L[DENS], R[DENS], L[PRES], R[PRES]) */
    movsd   PREVP(%rbp), %xmm0        /* L[DENS] */
    movsd   QM(%rbp), %xmm1           /* R[DENS] */
    minsd   %xmm1, %xmm0
    movsd   PREVP+32(%rbp), %xmm1     /* L[PRES] */
    minsd   %xmm1, %xmm0
    movsd   QM+32(%rbp), %xmm1        /* R[PRES] */
    minsd   %xmm1, %xmm0
    movsd   %xmm0, M_MIN(%rbp)

    /* if (m < tiny) { F=0; return; } */
    movsd   TINY_VAL(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    ja      .Lriemann_not_tiny        /* if tiny < m, continue */
    /* zero flux */
    leaq    (%r15,%r9,40), %rax       /* flux + 5*c*8 */
    movsd   .L0_0(%rip), %xmm0
    movsd   %xmm0, (%rax)
    movsd   %xmm0, 8(%rax)
    movsd   %xmm0, 16(%rax)
    movsd   %xmm0, 24(%rax)
    movsd   %xmm0, 32(%rax)
    jmp     .Lriemann_done

.Lriemann_not_tiny:
    /* al = sqrt(L[GAMC] * L[PRES] / L[DENS]) */
    movsd   PREVP(%rbp), %xmm0        /* L[DENS] */
    movsd   PREVP+32(%rbp), %xmm1     /* L[PRES] */
    movsd   PREVP+40(%rbp), %xmm2     /* L[GAMC] */
    mulsd   %xmm2, %xmm1
    divsd   %xmm0, %xmm1
    sqrtsd  %xmm1, %xmm0
    movsd   %xmm0, AL(%rbp)

    /* ar = sqrt(R[GAMC] * R[PRES] / R[DENS]) */
    movsd   QM(%rbp), %xmm1           /* R[DENS] */
    movsd   QM+32(%rbp), %xmm2        /* R[PRES] */
    movsd   QM+40(%rbp), %xmm3        /* R[GAMC] */
    mulsd   %xmm3, %xmm2
    divsd   %xmm1, %xmm2
    sqrtsd  %xmm2, %xmm1
    movsd   %xmm1, AR(%rbp)

    /* sl = min(L[VELX] - al, R[VELX] - ar) */
    movsd   PREVP+8(%rbp), %xmm2      /* L[VELX] */
    subsd   AL(%rbp), %xmm2
    movsd   QM+8(%rbp), %xmm3         /* R[VELX] */
    subsd   AR(%rbp), %xmm3
    movsd   %xmm2, %xmm0
    minsd   %xmm3, %xmm0
    movsd   %xmm0, SL(%rbp)

    /* sr = max(L[VELX] + al, R[VELX] + ar) */
    movsd   PREVP+8(%rbp), %xmm2
    addsd   AL(%rbp), %xmm2
    movsd   QM+8(%rbp), %xmm3
    addsd   AR(%rbp), %xmm3
    movsd   %xmm2, %xmm0
    maxsd   %xmm3, %xmm0
    movsd   %xmm0, SR(%rbp)

    /* cons(L, ul) */
    movsd   PREVP(%rbp), %xmm0        /* DENS */
    movsd   %xmm0, UL0(%rbp)          /* ul[0] = dens */
    movsd   PREVP+8(%rbp), %xmm1      /* VELX */
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, UL1(%rbp)          /* ul[1] = dens*velx */
    movsd   PREVP+16(%rbp), %xmm2     /* VELY */
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, UL2(%rbp)          /* ul[2] = dens*vely */
    movsd   PREVP+24(%rbp), %xmm3     /* VELZ */
    mulsd   %xmm0, %xmm3
    movsd   %xmm3, UL3(%rbp)          /* ul[3] = dens*velz */
    /* ul[4] = 0.5*dens*(velx^2+vely^2+velz^2) + RHOE */
    mulsd   %xmm1, %xmm1              /* (dens*velx)^2? Wait: need velx^2 * dens. Better compute directly. */
    /* We'll compute kinetic energy: 0.5*dens*(velx^2+vely^2+velz^2) */
    movsd   PREVP+8(%rbp), %xmm4      /* velx */
    mulsd   %xmm4, %xmm4              /* velx^2 */
    movsd   PREVP+16(%rbp), %xmm5     /* vely */
    mulsd   %xmm5, %xmm5              /* vely^2 */
    movsd   PREVP+24(%rbp), %xmm6     /* velz */
    mulsd   %xmm6, %xmm6              /* velz^2 */
    addsd   %xmm5, %xmm4
    addsd   %xmm6, %xmm4
    mulsd   .L0_5(%rip), %xmm4        /* 0.5*(velx^2+...) */
    mulsd   %xmm0, %xmm4              /* 0.5*dens*(...) */
    addsd   PREVP+48(%rbp), %xmm4     /* + RHOE */
    movsd   %xmm4, UL4(%rbp)

    /* cons(R, ur) */
    movsd   QM(%rbp), %xmm0           /* DENS */
    movsd   %xmm0, UR0(%rbp)
    movsd   QM+8(%rbp), %xmm1         /* VELX */
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, UR1(%rbp)
    movsd   QM+16(%rbp), %xmm2        /* VELY */
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, UR2(%rbp)
    movsd   QM+24(%rbp), %xmm3        /* VELZ */
    mulsd   %xmm0, %xmm3
    movsd   %xmm3, UR3(%rbp)
    movsd   QM+8(%rbp), %xmm4         /* velx */
    mulsd   %xmm4, %xmm4
    movsd   QM+16(%rbp), %xmm5
    mulsd   %xmm5, %xmm5
    movsd   QM+24(%rbp), %xmm6
    mulsd   %xmm6, %xmm6
    addsd   %xmm5, %xmm4
    addsd   %xmm6, %xmm4
    mulsd   .L0_5(%rip), %xmm4
    mulsd   %xmm0, %xmm4
    addsd   QM+48(%rbp), %xmm4
    movsd   %xmm4, UR4(%rbp)

    /* phys(L, ul, fl) */
    /* fl[v] = ul[v] * un; fl[1] += pres; fl[4] = (ul[4] + pres) * un */
    movsd   PREVP+8(%rbp), %xmm0      /* un = velx */
    movsd   UL0(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, FL0(%rbp)
    movsd   UL1(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   PREVP+32(%rbp), %xmm1     /* + pres */
    movsd   %xmm1, FL1(%rbp)
    movsd   UL2(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, FL2(%rbp)
    movsd   UL3(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, FL3(%rbp)
    movsd   UL4(%rbp), %xmm1
    addsd   PREVP+32(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, FL4(%rbp)

    /* phys(R, ur, fr) */
    movsd   QM+8(%rbp), %xmm0         /* un = velx */
    movsd   UR0(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, FR0(%rbp)
    movsd   UR1(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   QM+32(%rbp), %xmm1
    movsd   %xmm1, FR1(%rbp)
    movsd   UR2(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, FR2(%rbp)
    movsd   UR3(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, FR3(%rbp)
    movsd   UR4(%rbp), %xmm1
    addsd   QM+32(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, FR4(%rbp)

    /* Riemann branches */
    testq   %r11, %r11                /* hll */
    jz      .Lriemann_exact

    /* HLL branch */
    movsd   SL(%rbp), %xmm0
    ucomisd .L0_0(%rip), %xmm0
    jbe     .Lhll_sr_check            /* if sl <= 0 check sr */
    /* sl > 0: F = fl */
    leaq    (%r15,%r9,40), %rax
    movsd   FL0(%rbp), %xmm0
    movsd   %xmm0, (%rax)
    movsd   FL1(%rbp), %xmm0
    movsd   %xmm0, 8(%rax)
    movsd   FL2(%rbp), %xmm0
    movsd   %xmm0, 16(%rax)
    movsd   FL3(%rbp), %xmm0
    movsd   %xmm0, 24(%rax)
    movsd   FL4(%rbp), %xmm0
    movsd   %xmm0, 32(%rax)
    jmp     .Lriemann_done

.Lhll_sr_check:
    movsd   SR(%rbp), %xmm0
    ucomisd .L0_0(%rip), %xmm0
    jae     .Lhll_middle              /* if sr >= 0, middle */
    /* sr < 0: F = fr */
    leaq    (%r15,%r9,40), %rax
    movsd   FR0(%rbp), %xmm0
    movsd   %xmm0, (%rax)
    movsd   FR1(%rbp), %xmm0
    movsd   %xmm0, 8(%rax)
    movsd   FR2(%rbp), %xmm0
    movsd   %xmm0, 16(%rax)
    movsd   FR3(%rbp), %xmm0
    movsd   %xmm0, 24(%rax)
    movsd   FR4(%rbp), %xmm0
    movsd   %xmm0, 32(%rax)
    jmp     .Lriemann_done

.Lhll_middle:
    /* F = (sr*fl - sl*fr + sr*sl*(ur - ul)) / (sr - sl) */
    movsd   SR(%rbp), %xmm0
    movsd   SL(%rbp), %xmm1
    subsd   %xmm1, %xmm0              /* sr - sl */
    movsd   %xmm0, %xmm12             /* denom */
    leaq    (%r15,%r9,40), %rax
    /* Compute for each v=0..4 */
    /* v=0 */
    movsd   SR(%rbp), %xmm0
    mulsd   FL0(%rbp), %xmm0
    movsd   SL(%rbp), %xmm1
    mulsd   FR0(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   UR0(%rbp), %xmm1
    subsd   UL0(%rbp), %xmm1
    mulsd   SR(%rbp), %xmm1
    mulsd   SL(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm12, %xmm0
    movsd   %xmm0, (%rax)
    /* v=1 */
    movsd   SR(%rbp), %xmm0
    mulsd   FL1(%rbp), %xmm0
    movsd   SL(%rbp), %xmm1
    mulsd   FR1(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   UR1(%rbp), %xmm1
    subsd   UL1(%rbp), %xmm1
    mulsd   SR(%rbp), %xmm1
    mulsd   SL(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm12, %xmm0
    movsd   %xmm0, 8(%rax)
    /* v=2 */
    movsd   SR(%rbp), %xmm0
    mulsd   FL2(%rbp), %xmm0
    movsd   SL(%rbp), %xmm1
    mulsd   FR2(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   UR2(%rbp), %xmm1
    subsd   UL2(%rbp), %xmm1
    mulsd   SR(%rbp), %xmm1
    mulsd   SL(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm12, %xmm0
    movsd   %xmm0, 16(%rax)
    /* v=3 */
    movsd   SR(%rbp), %xmm0
    mulsd   FL3(%rbp), %xmm0
    movsd   SL(%rbp), %xmm1
    mulsd   FR3(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   UR3(%rbp), %xmm1
    subsd   UL3(%rbp), %xmm1
    mulsd   SR(%rbp), %xmm1
    mulsd   SL(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm12, %xmm0
    movsd   %xmm0, 24(%rax)
    /* v=4 */
    movsd   SR(%rbp), %xmm0
    mulsd   FL4(%rbp), %xmm0
    movsd   SL(%rbp), %xmm1
    mulsd   FR4(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   UR4(%rbp), %xmm1
    subsd   UL4(%rbp), %xmm1
    mulsd   SR(%rbp), %xmm1
    mulsd   SL(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm12, %xmm0
    movsd   %xmm0, 32(%rax)
    jmp     .Lriemann_done

.Lriemann_exact:
    /* Exact Riemann solver (non-HLL) */
    movsd   SL(%rbp), %xmm0
    ucomisd .L0_0(%rip), %xmm0
    jbe     .Lexact_sr_check          /* if sl <= 0 check sr */
    /* sl >= 0: F = fl */
    leaq    (%r15,%r9,40), %rax
    movsd   FL0(%rbp), %xmm0
    movsd   %xmm0, (%rax)
    movsd   FL1(%rbp), %xmm0
    movsd   %xmm0, 8(%rax)
    movsd   FL2(%rbp), %xmm0
    movsd   %xmm0, 16(%rax)
    movsd   FL3(%rbp), %xmm0
    movsd   %xmm0, 24(%rax)
    movsd   FL4(%rbp), %xmm0
    movsd   %xmm0, 32(%rax)
    jmp     .Lriemann_done

.Lexact_sr_check:
    movsd   SR(%rbp), %xmm0
    ucomisd .L0_0(%rip), %xmm0
    jb      .Lexact_middle            /* if sr < 0, middle */
    /* sr < 0: F = fr */
    leaq    (%r15,%r9,40), %rax
    movsd   FR0(%rbp), %xmm0
    movsd   %xmm0, (%rax)
    movsd   FR1(%rbp), %xmm0
    movsd   %xmm0, 8(%rax)
    movsd   FR2(%rbp), %xmm0
    movsd   %xmm0, 16(%rax)
    movsd   FR3(%rbp), %xmm0
    movsd   %xmm0, 24(%rax)
    movsd   FR4(%rbp), %xmm0
    movsd   %xmm0, 32(%rax)
    jmp     .Lriemann_done

.Lexact_middle:
    /* lm = L[DENS] * (sl - L[VELX]) */
    movsd   PREVP(%rbp), %xmm0        /* L[DENS] */
    movsd   SL(%rbp), %xmm1
    subsd   PREVP+8(%rbp), %xmm1      /* sl - L[VELX] */
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, %xmm12             /* lm */
    /* rm = R[DENS] * (sr - R[VELX]) */
    movsd   QM(%rbp), %xmm0           /* R[DENS] */
    movsd   SR(%rbp), %xmm1
    subsd   QM+8(%rbp), %xmm1         /* sr - R[VELX] */
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, %xmm13             /* rm */

    /* contact = (rm*R[VELX] - lm*L[VELX] + L[PRES] - R[PRES]) / (rm - lm) */
    movsd   %xmm13, %xmm0
    mulsd   QM+8(%rbp), %xmm0         /* rm * R[VELX] */
    movsd   %xmm12, %xmm1
    mulsd   PREVP+8(%rbp), %xmm1      /* lm * L[VELX] */
    subsd   %xmm1, %xmm0
    movsd   PREVP+32(%rbp), %xmm1     /* L[PRES] */
    addsd   %xmm1, %xmm0
    movsd   QM+32(%rbp), %xmm1        /* R[PRES] */
    subsd   %xmm1, %xmm0
    movsd   %xmm13, %xmm1
    subsd   %xmm12, %xmm1             /* rm - lm */
    divsd   %xmm1, %xmm0
    movsd   %xmm0, CONTACT(%rbp)

    /* pstar = lm * (contact - L[VELX]) + L[PRES] */
    movsd   CONTACT(%rbp), %xmm0
    subsd   PREVP+8(%rbp), %xmm0      /* contact - L[VELX] */
    mulsd   %xmm12, %xmm0             /* lm * (...) */
    addsd   PREVP+32(%rbp), %xmm0     /* + L[PRES] */
    movsd   %xmm0, PSTAR(%rbp)

    /* if (contact >= 0) use left star, else right star */
    ucomisd .L0_0(%rip), %xmm0        /* Actually we need to compare contact with 0 */
    movsd   CONTACT(%rbp), %xmm0
    ucomisd .L0_0(%rip), %xmm0
    jb      .Lstar_right

    /* star(L, ul, sl, contact, pstar, us) */
    /* numer = sl - L[VELX] */
    movsd   SL(%rbp), %xmm0
    subsd   PREVP+8(%rbp), %xmm0
    movsd   %xmm0, NUMER(%rbp)
    /* denom = sl - contact */
    movsd   SL(%rbp), %xmm0
    subsd   CONTACT(%rbp), %xmm0
    movsd   %xmm0, DENOM(%rbp)
    /* us[0] = L[DENS] * numer / denom */
    movsd   PREVP(%rbp), %xmm0
    mulsd   NUMER(%rbp), %xmm0
    divsd   DENOM(%rbp), %xmm0
    movsd   %xmm0, US0(%rbp)
    /* us[2] = ul[2] * numer / denom */
    movsd   UL2(%rbp), %xmm0
    mulsd   NUMER(%rbp), %xmm0
    divsd   DENOM(%rbp), %xmm0
    movsd   %xmm0, US2(%rbp)
    /* us[3] = ul[3] * numer / denom */
    movsd   UL3(%rbp), %xmm0
    mulsd   NUMER(%rbp), %xmm0
    divsd   DENOM(%rbp), %xmm0
    movsd   %xmm0, US3(%rbp)
    /* us[1] = us[0] * contact */
    movsd   US0(%rbp), %xmm0
    mulsd   CONTACT(%rbp), %xmm0
    movsd   %xmm0, US1(%rbp)
    /* us[4] = (ul[4]*numer + pstar*contact - L[PRES]*L[VELX]) / denom */
    movsd   UL4(%rbp), %xmm0
    mulsd   NUMER(%rbp), %xmm0
    movsd   PSTAR(%rbp), %xmm1
    mulsd   CONTACT(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   PREVP+32(%rbp), %xmm1
    mulsd   PREVP+8(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    divsd   DENOM(%rbp), %xmm0
    movsd   %xmm0, US4(%rbp)

    /* F = fl + sl * (us - ul) */
    leaq    (%r15,%r9,40), %rax
    movsd   SL(%rbp), %xmm12
    /* v=0 */
    movsd   US0(%rbp), %xmm0
    subsd   UL0(%rbp), %xmm0
    mulsd   %xmm12, %xmm0
    addsd   FL0(%rbp), %xmm0
    movsd   %xmm0, (%rax)
    /* v=1 */
    movsd   US1(%rbp), %xmm0
    subsd   UL1(%rbp), %xmm0
    mulsd   %xmm12, %xmm0
    addsd   FL1(%rbp), %xmm0
    movsd   %xmm0, 8(%rax)
    /* v=2 */
    movsd   US2(%rbp), %xmm0
    subsd   UL2(%rbp), %xmm0
    mulsd   %xmm12, %xmm0
    addsd   FL2(%rbp), %xmm0
    movsd   %xmm0, 16(%rax)
    /* v=3 */
    movsd   US3(%rbp), %xmm0
    subsd   UL3(%rbp), %xmm0
    mulsd   %xmm12, %xmm0
    addsd   FL3(%rbp), %xmm0
    movsd   %xmm0, 24(%rax)
    /* v=4 */
    movsd   US4(%rbp), %xmm0
    subsd   UL4(%rbp), %xmm0
    mulsd   %xmm12, %xmm0
    addsd   FL4(%rbp), %xmm0
    movsd   %xmm0, 32(%rax)
    jmp     .Lriemann_done

.Lstar_right:
    /* star(R, ur, sr, contact, pstar, us) */
    /* numer = sr - R[VELX] */
    movsd   SR(%rbp), %xmm0
    subsd   QM+8(%rbp), %xmm0
    movsd   %xmm0, NUMER(%rbp)
    /* denom = sr - contact */
    movsd   SR(%rbp), %xmm0
    subsd   CONTACT(%rbp), %xmm0
    movsd   %xmm0, DENOM(%rbp)
    /* us[0] = R[DENS] * numer / denom */
    movsd   QM(%rbp), %xmm0
    mulsd   NUMER(%rbp), %xmm0
    divsd   DENOM(%rbp), %xmm0
    movsd   %xmm0, US0(%rbp)
    /* us[2] = ur[2] * numer / denom */
    movsd   UR2(%rbp), %xmm0
    mulsd   NUMER(%rbp), %xmm0
    divsd   DENOM(%rbp), %xmm0
    movsd   %xmm0, US2(%rbp)
    /* us[3] = ur[3] * numer / denom */
    movsd   UR3(%rbp), %xmm0
    mulsd   NUMER(%rbp), %xmm0
    divsd   DENOM(%rbp), %xmm0
    movsd   %xmm0, US3(%rbp)
    /* us[1] = us[0] * contact */
    movsd   US0(%rbp), %xmm0
    mulsd   CONTACT(%rbp), %xmm0
    movsd   %xmm0, US1(%rbp)
    /* us[4] = (ur[4]*numer + pstar*contact - R[PRES]*R[VELX]) / denom */
    movsd   UR4(%rbp), %xmm0
    mulsd   NUMER(%rbp), %xmm0
    movsd   PSTAR(%rbp), %xmm1
    mulsd   CONTACT(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   QM+32(%rbp), %xmm1
    mulsd   QM+8(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    divsd   DENOM(%rbp), %xmm0
    movsd   %xmm0, US4(%rbp)

    /* F = fr + sr * (us - ur) */
    leaq    (%r15,%r9,40), %rax
    movsd   SR(%rbp), %xmm12
    /* v=0 */
    movsd   US0(%rbp), %xmm0
    subsd   UR0(%rbp), %xmm0
    mulsd   %xmm12, %xmm0
    addsd   FR0(%rbp), %xmm0
    movsd   %xmm0, (%rax)
    /* v=1 */
    movsd   US1(%rbp), %xmm0
    subsd   UR1(%rbp), %xmm0
    mulsd   %xmm12, %xmm0
    addsd   FR1(%rbp), %xmm0
    movsd   %xmm0, 8(%rax)
    /* v=2 */
    movsd   US2(%rbp), %xmm0
    subsd   UR2(%rbp), %xmm0
    mulsd   %xmm12, %xmm0
    addsd   FR2(%rbp), %xmm0
    movsd   %xmm0, 16(%rax)
    /* v=3 */
    movsd   US3(%rbp), %xmm0
    subsd   UR3(%rbp), %xmm0
    mulsd   %xmm12, %xmm0
    addsd   FR3(%rbp), %xmm0
    movsd   %xmm0, 24(%rax)
    /* v=4 */
    movsd   US4(%rbp), %xmm0
    subsd   UR4(%rbp), %xmm0
    mulsd   %xmm12, %xmm0
    addsd   FR4(%rbp), %xmm0
    movsd   %xmm0, 32(%rax)

.Lriemann_done:
    /* Viscosity */
    movsd   CVISC(%rbp), %xmm0
    ucomisd .L0_0(%rip), %xmm0
    je      .Lvisc_done
    /* if (cvisc != 0) { ... } */
    /* a = &Q(c-1,0), b = &Q(c,0) */
    /* We have %r10 = &Q(c,0). So a = %r10 - 56 (since 7*8=56). */
    leaq    -56(%r10), %rax           /* a */
    /* d = a[VELX] - b[VELX] */
    movsd   8(%rax), %xmm0            /* a[VELX] */
    movsd   8(%r10), %xmm1            /* b[VELX] */
    subsd   %xmm1, %xmm0
    /* nu = cvisc * (d > 0 ? d : 0) */
    ucomisd .L0_0(%rip), %xmm0
    jbe     .Lvisc_done               /* if d <= 0, nu=0 */
    mulsd   CVISC(%rbp), %xmm0        /* nu */
    /* cons(a, ua) */
    movsd   (%rax), %xmm1             /* a[DENS] */
    movsd   %xmm1, UA0(%rbp)
    movsd   8(%rax), %xmm2            /* a[VELX] */
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, UA1(%rbp)
    movsd   16(%rax), %xmm2           /* a[VELY] */
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, UA2(%rbp)
    movsd   24(%rax), %xmm2           /* a[VELZ] */
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, UA3(%rbp)
    /* ua[4] = 0.5*dens*(velx^2+vely^2+velz^2) + RHOE */
    movsd   8(%rax), %xmm2
    mulsd   %xmm2, %xmm2
    movsd   16(%rax), %xmm3
    mulsd   %xmm3, %xmm3
    movsd   24(%rax), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2
    mulsd   .L0_5(%rip), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   48(%rax), %xmm2
    movsd   %xmm2, UA4(%rbp)

    /* cons(b, ub) */
    movsd   (%r10), %xmm1             /* b[DENS] */
    movsd   %xmm1, UB0(%rbp)
    movsd   8(%r10), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, UB1(%rbp)
    movsd   16(%r10), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, UB2(%rbp)
    movsd   24(%r10), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, UB3(%rbp)
    movsd   8(%r10), %xmm2
    mulsd   %xmm2, %xmm2
    movsd   16(%r10), %xmm3
    mulsd   %xmm3, %xmm3
    movsd   24(%r10), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2
    mulsd   .L0_5(%rip), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   48(%r10), %xmm2
    movsd   %xmm2, UB4(%rbp)

    /* F[v] += nu * (ua[v] - ub[v]) */
    leaq    (%r15,%r9,40), %rax       /* F */
    /* v=0 */
    movsd   UA0(%rbp), %xmm1
    subsd   UB0(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%rax), %xmm1
    movsd   %xmm1, (%rax)
    /* v=1 */
    movsd   UA1(%rbp), %xmm1
    subsd   UB1(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   8(%rax), %xmm1
    movsd   %xmm1, 8(%rax)
    /* v=2 */
    movsd   UA2(%rbp), %xmm1
    subsd   UB2(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   16(%rax), %xmm1
    movsd   %xmm1, 16(%rax)
    /* v=3 */
    movsd   UA3(%rbp), %xmm1
    subsd   UB3(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   24(%rax), %xmm1
    movsd   %xmm1, 24(%rax)
    /* v=4 */
    movsd   UA4(%rbp), %xmm1
    subsd   UB4(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   32(%rax), %xmm1
    movsd   %xmm1, 32(%rax)

.Lvisc_done:

.Lskip_riemann:
    /* Copy qp to prevp for next iteration */
    movq    QP(%rbp), %rax
    movq    %rax, PREVP(%rbp)
    movq    QP+8(%rbp), %rax
    movq    %rax, PREVP+8(%rbp)
    movq    QP+16(%rbp), %rax
    movq    %rax, PREVP+16(%rbp)
    movq    QP+24(%rbp), %rax
    movq    %rax, PREVP+24(%rbp)
    movq    QP+32(%rbp), %rax
    movq    %rax, PREVP+32(%rbp)
    movq    QP+40(%rbp), %rax
    movq    %rax, PREVP+40(%rbp)
    movq    QP+48(%rbp), %rax
    movq    %rax, PREVP+48(%rbp)

    /* Increment c */
    incq    %r9
    cmpq    %r12, %r9
    jle     .Lloop_start

    /* Epilogue */
    addq    $STACK_SIZE, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/* Constants in .rodata */
.section .rodata
.L1e_99:
    .double 1e-99
.L0_85:
    .double 0.85
.L0_10:
    .double 0.10
.L1_0:
    .double 1.0
.L0_0:
    .double 0.0
.L0_75:
    .double 0.75
.L0_50:
    .double 0.50
.L2_0:
    .double 2.0
.L7_0:
    .double 7.0
.L11_0:
    .double 11.0
.L6_0:
    .double 6.0
.Lm1_0:
    .double -1.0
.L5_0:
    .double 5.0
.L13_12:
    .double 1.0833333333333333
.L0_25:
    .double 0.25
.L4_0:
    .double 4.0
.L3_0:
    .double 3.0
.L1e_36:
    .double 1e-36
.L0_1:
    .double 0.1
.L0_6:
    .double 0.6
.L0_3:
    .double 0.3
.L0_5:
    .double 0.5

.size ni_faceflux, .-ni_faceflux
