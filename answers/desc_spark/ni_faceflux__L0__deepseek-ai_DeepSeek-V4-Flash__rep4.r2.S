/* ni_faceflux.S - x86-64 AT&T syntax, System V calling convention */
.globl ni_faceflux

.text

/* Constants */
.Lc_1e99:   .double 1e-99
.Lc_0p85:   .double 0.85
.Lc_0p10:   .double 0.10
.Lc_1p0:    .double 1.0
.Lc_0p75:   .double 0.75
.Lc_0p50:   .double 0.50
.Lc_1e36:   .double 1e-36
.Lc_neg7:   .double -7.0
.Lc_11:     .double 11.0
.Lc_1_6:    .double 0.16666666666666666
.Lc_neg1:   .double -1.0
.Lc_5:      .double 5.0
.Lc_2:      .double 2.0
.Lc_4:      .double 4.0
.Lc_3:      .double 3.0
.Lc_13_12:  .double 1.0833333333333333
.Lc_0p25:   .double 0.25
.Lc_0p1:    .double 0.1
.Lc_0p6:    .double 0.6
.Lc_0p3:    .double 0.3
.Lc_0p5:    .double 0.5

/* Stack layout (all offsets from rbp after prologue) */
/* We allocate a large chunk and use explicit offsets */
#define SAVE_RBX     -8
#define SAVE_R12     -16
#define SAVE_R13     -24
#define SAVE_R14     -32
#define SAVE_R15     -40
#define N_VAL        -48
#define Q_VAL        -56
#define SHOCK_VAL    -64
#define HYBRID_VAL   -68    /* 4 bytes */
#define TINY_VAL     -72    /* 8 bytes */
#define SMALLDENS_VAL -80
#define SMALLPRES_VAL -88
#define CVISC_VAL    -96
#define FLUX_VAL     -104
#define F_VAL        -112   /* flattening factor */
#define PREVP        -128   /* 7 doubles = 56 bytes, PREVP..PREVP+48 */
#define QM           -184   /* 7 doubles = 56 bytes, QM..QM+48 */
#define QP           -240   /* 7 doubles = 56 bytes, QP..QP+48 */
/* Temporary space for riemann: we'll use stack area below QP */
#define TMP_UL       -296   /* 5 doubles = 40 bytes */
#define TMP_UR       -336   /* 5 doubles = 40 bytes */
#define TMP_FL       -376   /* 5 doubles = 40 bytes */
#define TMP_FR       -416   /* 5 doubles = 40 bytes */
#define TMP_US       -456   /* 5 doubles = 40 bytes */
#define TMP_STAR     -496   /* used for s0..s4 and b1,b2,b3 etc */
#define STACK_SIZE   512

/*
 * Register usage:
 * %rbx = c (current cell index)
 * %r12 = pointer to Q(c,0)
 * %r13 = loop counter for v (0..6)
 * %r14 = q base pointer (from Q_VAL)
 * %r15 = shock base pointer
 */

ni_faceflux:
    pushq %rbp
    movq  %rsp, %rbp
    subq  $STACK_SIZE, %rsp

    /* Save callee-saved registers */
    movq %rbx, SAVE_RBX(%rbp)
    movq %r12, SAVE_R12(%rbp)
    movq %r13, SAVE_R13(%rbp)
    movq %r14, SAVE_R14(%rbp)
    movq %r15, SAVE_R15(%rbp)

    /* Save arguments */
    movq %rdi, N_VAL(%rbp)
    movq %rsi, Q_VAL(%rbp)
    movq %rdx, SHOCK_VAL(%rbp)
    movl %ecx, HYBRID_VAL(%rbp)
    movsd %xmm2, TINY_VAL(%rbp)
    movsd %xmm3, SMALLDENS_VAL(%rbp)
    movsd %xmm4, SMALLPRES_VAL(%rbp)
    movsd %xmm5, CVISC_VAL(%rbp)
    movq %r9, FLUX_VAL(%rbp)

    /* Initialize prevp[0..6] = 0 */
    xorps %xmm0, %xmm0
    movl $0, %eax
.Linit_prev:
    movsd %xmm0, PREVP(%rbp,%rax,8)
    incq %rax
    cmpq $7, %rax
    jl .Linit_prev

    /* c = -1 */
    movq $-1, %rbx

.Lloop_c:
    /* Compute pointer to Q(c,0) = q + 56*(c+3) */
    movq Q_VAL(%rbp), %r14
    leaq (%rbx), %rax
    addq $3, %rax
    imulq $56, %rax, %rax
    leaq (%r14,%rax), %r12    /* r12 = &Q(c,0) */

    /* ---- flattening(q, c) ---- */
    /* dp = Q(c+1,PRES) - Q(c-1,PRES); PRES offset = 5 */
    movsd 6*8(%r12), %xmm0    /* Q(c+1,PRES) */
    subsd -2*8(%r12), %xmm0   /* Q(c-1,PRES) */
    /* dp = abs(dp) */
    movsd %xmm0, %xmm1
    pxor %xmm0, %xmm0
    comisd %xmm0, %xmm1
    jae .Labs1_done
    xorpd %xmm0, %xmm0
    subsd %xmm1, %xmm0
    movsd %xmm0, %xmm1
.Labs1_done:
    /* dp2 = Q(c+2,PRES) - Q(c-2,PRES) */
    movsd 7*8(%r12), %xmm2
    subsd -3*8(%r12), %xmm2
    /* abs(dp2) */
    movsd %xmm2, %xmm3
    pxor %xmm0, %xmm0
    comisd %xmm0, %xmm3
    jae .Labs2_done
    xorpd %xmm0, %xmm0
    subsd %xmm3, %xmm0
    movsd %xmm0, %xmm3
.Labs2_done:
    /* denom = max(dp2, 1e-99) */
    movsd .Lc_1e99(%rip), %xmm0
    maxsd %xmm0, %xmm3
    /* b = dp / denom */
    divsd %xmm3, %xmm1
    /* z = dp / (GAMC * PRES) */
    movsd 6*8(%r12), %xmm2    /* GAMC */
    mulsd 5*8(%r12), %xmm2    /* GAMC*PRES */
    movsd %xmm1, %xmm3
    mulsd %xmm3, %xmm3
    /* Actually compute z = dp / (GAMC*PRES) */
    /* We have dp in xmm1 (abs already), but need original dp for z */
    /* Recompute dp without abs */
    movsd 6*8(%r12), %xmm0
    subsd -2*8(%r12), %xmm0  /* dp (signed) */
    divsd %xmm2, %xmm0       /* z = dp/(GAMC*PRES) */
    movsd %xmm0, %xmm4       /* save z */

    /* a = (0.85 - b) / 0.10 */
    movsd .Lc_0p85(%rip), %xmm0
    subsd %xmm1, %xmm0       /* 0.85 - b (b = abs(dp)/denom) */
    divsd .Lc_0p10(%rip), %xmm0
    /* clamp a to [0,1] */
    movsd .Lc_1p0(%rip), %xmm1
    minsd %xmm1, %xmm0
    xorps %xmm1, %xmm1
    maxsd %xmm1, %xmm0       /* a in xmm0 */

    /* Check Q(c+1,VELX) < Q(c,VELX) */
    movsd 9*8(%r12), %xmm1    /* Q(c+1,VELX) */
    movsd 1*8(%r12), %xmm2    /* Q(c,VELX) */
    comisd %xmm2, %xmm1
    jae .Lflatten_done
    /* fz = (0.75 - z) / 0.50 */
    movsd .Lc_0p75(%rip), %xmm1
    subsd %xmm4, %xmm1
    divsd .Lc_0p50(%rip), %xmm1
    /* clamp fz to [0,1] */
    movsd .Lc_1p0(%rip), %xmm2
    minsd %xmm2, %xmm1
    xorps %xmm2, %xmm2
    maxsd %xmm2, %xmm1
    /* f = max(a, fz) */
    maxsd %xmm0, %xmm1
    movsd %xmm1, %xmm0
.Lflatten_done:
    /* min(f, 1.0) */
    movsd .Lc_1p0(%rip), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, F_VAL(%rbp)  /* save f */

    /* ---- reconstruct(q, c, f, smalldens, smallpres) ---- */
    movl $0, %r13d            /* v index */

.Lrec_loop:
    /* Load s0..s4 = Q(c-2,v), Q(c-1,v), Q(c,v), Q(c+1,v), Q(c+2,v) */
    /* Offsets: Q(c-2) = -14*8, Q(c-1) = -7*8, Q(c) = 0, Q(c+1) = 7*8, Q(c+2) = 14*8 */
    movsd -14*8(%r12,%r13,8), %xmm0  /* s0 */
    movsd -7*8(%r12,%r13,8), %xmm1   /* s1 */
    movsd 0*8(%r12,%r13,8), %xmm2    /* s2 */
    movsd 7*8(%r12,%r13,8), %xmm3    /* s3 */
    movsd 14*8(%r12,%r13,8), %xmm4   /* s4 */

    /* Compute cp1 = (2*s0 - 7*s1 + 11*s2)/6 */
    movsd %xmm0, %xmm5
    addsd %xmm0, %xmm5       /* 2*s0 */
    movsd .Lc_neg7(%rip), %xmm6
    mulsd %xmm1, %xmm6       /* -7*s1 */
    addsd %xmm6, %xmm5
    movsd .Lc_11(%rip), %xmm6
    mulsd %xmm2, %xmm6       /* 11*s2 */
    addsd %xmm6, %xmm5
    mulsd .Lc_1_6(%rip), %xmm5
    movsd %xmm5, TMP_STAR(%rbp)

    /* cp2 = (-s1 + 5*s2 + 2*s3)/6 */
    movsd .Lc_neg1(%rip), %xmm5
    mulsd %xmm1, %xmm5
    movsd .Lc_5(%rip), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd .Lc_2(%rip), %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    mulsd .Lc_1_6(%rip), %xmm5
    movsd %xmm5, TMP_STAR+8(%rbp)

    /* cp3 = (2*s2 + 5*s3 - s4)/6 */
    movsd %xmm2, %xmm5
    addsd %xmm2, %xmm5       /* 2*s2 */
    movsd .Lc_5(%rip), %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    movsd .Lc_neg1(%rip), %xmm6
    mulsd %xmm4, %xmm6
    addsd %xmm6, %xmm5
    mulsd .Lc_1_6(%rip), %xmm5
    movsd %xmm5, TMP_STAR+16(%rbp)

    /* Compute cm1 = (-s0 + 5*s1 + 2*s2)/6 */
    movsd .Lc_neg1(%rip), %xmm5
    mulsd %xmm0, %xmm5
    movsd .Lc_5(%rip), %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm6, %xmm5
    movsd .Lc_2(%rip), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    mulsd .Lc_1_6(%rip), %xmm5
    movsd %xmm5, TMP_STAR+24(%rbp)

    /* cm2 = (2*s1 + 5*s2 - s3)/6 */
    movsd .Lc_2(%rip), %xmm5
    mulsd %xmm1, %xmm5
    movsd .Lc_5(%rip), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd .Lc_neg1(%rip), %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    mulsd .Lc_1_6(%rip), %xmm5
    movsd %xmm5, TMP_STAR+32(%rbp)

    /* cm3 = (11*s2 - 7*s3 + 2*s4)/6 */
    movsd .Lc_11(%rip), %xmm5
    mulsd %xmm2, %xmm5
    movsd .Lc_neg7(%rip), %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    movsd .Lc_2(%rip), %xmm6
    mulsd %xmm4, %xmm6
    addsd %xmm6, %xmm5
    mulsd .Lc_1_6(%rip), %xmm5
    movsd %xmm5, TMP_STAR+40(%rbp)

    /* Compute b1, b2, b3 */
    /* b1: t = s0 - 2*s1 + s2, u = s0 - 4*s1 + 3*s2 */
    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    addsd %xmm1, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5       /* t */
    movsd %xmm0, %xmm6
    movsd .Lc_4(%rip), %xmm7
    mulsd %xmm1, %xmm7
    subsd %xmm7, %xmm6
    movsd .Lc_3(%rip), %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm6       /* u */
    mulsd %xmm5, %xmm5
    mulsd .Lc_13_12(%rip), %xmm5
    mulsd %xmm6, %xmm6
    mulsd .Lc_0p25(%rip), %xmm6
    addsd %xmm6, %xmm5       /* b1 */
    movsd %xmm5, TMP_STAR+48(%rbp)

    /* b2: t = s1 - 2*s2 + s3, u = s1 - s3 */
    movsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    addsd %xmm2, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm3, %xmm5       /* t */
    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6       /* u */
    mulsd %xmm5, %xmm5
    mulsd .Lc_13_12(%rip), %xmm5
    mulsd %xmm6, %xmm6
    mulsd .Lc_0p25(%rip), %xmm6
    addsd %xmm6, %xmm5       /* b2 */
    movsd %xmm5, TMP_STAR+56(%rbp)

    /* b3: t = s2 - 2*s3 + s4, u = 3*s2 - 4*s3 + s4 */
    movsd %xmm2, %xmm5
    movsd %xmm3, %xmm6
    addsd %xmm3, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5       /* t */
    movsd .Lc_3(%rip), %xmm6
    mulsd %xmm2, %xmm6
    movsd .Lc_4(%rip), %xmm7
    mulsd %xmm3, %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm4, %xmm6       /* u */
    mulsd %xmm5, %xmm5
    mulsd .Lc_13_12(%rip), %xmm5
    mulsd %xmm6, %xmm6
    mulsd .Lc_0p25(%rip), %xmm6
    addsd %xmm6, %xmm5       /* b3 */
    movsd %xmm5, TMP_STAR+64(%rbp)

    /* tau = abs(b1 - b3) */
    movsd TMP_STAR+48(%rbp), %xmm5
    subsd TMP_STAR+64(%rbp), %xmm5
    movsd %xmm5, %xmm8
    pxor %xmm6, %xmm6
    comisd %xmm6, %xmm8
    jae .Ltau_done
    xorpd %xmm6, %xmm6
    subsd %xmm8, %xmm6
    movsd %xmm6, %xmm8
.Ltau_done:
    /* b1 = 1 + tau/(b1+1e-36) */
    movsd TMP_STAR+48(%rbp), %xmm5
    addsd .Lc_1e36(%rip), %xmm5
    movsd %xmm8, %xmm6
    divsd %xmm5, %xmm6
    addsd .Lc_1p0(%rip), %xmm6
    movsd %xmm6, TMP_STAR+48(%rbp)

    /* b2 = 1 + tau/(b2+1e-36) */
    movsd TMP_STAR+56(%rbp), %xmm5
    addsd .Lc_1e36(%rip), %xmm5
    movsd %xmm8, %xmm6
    divsd %xmm5, %xmm6
    addsd .Lc_1p0(%rip), %xmm6
    movsd %xmm6, TMP_STAR+56(%rbp)

    /* b3 = 1 + tau/(b3+1e-36) */
    movsd TMP_STAR+64(%rbp), %xmm5
    addsd .Lc_1e36(%rip), %xmm5
    movsd %xmm8, %xmm6
    divsd %xmm5, %xmm6
    addsd .Lc_1p0(%rip), %xmm6
    movsd %xmm6, TMP_STAR+64(%rbp)

    /* Compute weights and up */
    /* w1_up = 0.1*b1, w2_up = 0.6*b2, w3_up = 0.3*b3 */
    movsd TMP_STAR+48(%rbp), %xmm5
    mulsd .Lc_0p1(%rip), %xmm5   /* w1 */
    movsd TMP_STAR+56(%rbp), %xmm6
    mulsd .Lc_0p6(%rip), %xmm6   /* w2 */
    movsd TMP_STAR+64(%rbp), %xmm7
    mulsd .Lc_0p3(%rip), %xmm7   /* w3 */
    /* sum = w1+w2+w3 */
    movsd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    addsd %xmm7, %xmm8
    /* up = (w1*cp1 + w2*cp2 + w3*cp3)/sum */
    movsd TMP_STAR(%rbp), %xmm0   /* cp1 */
    mulsd %xmm5, %xmm0
    movsd TMP_STAR+8(%rbp), %xmm1 /* cp2 */
    mulsd %xmm6, %xmm1
    addsd %xmm1, %xmm0
    movsd TMP_STAR+16(%rbp), %xmm1 /* cp3 */
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm8, %xmm0        /* up */
    movsd %xmm0, %xmm9        /* save up */

    /* w1_um = 0.3*b1, w2_um = 0.6*b2, w3_um = 0.1*b3 */
    movsd TMP_STAR+48(%rbp), %xmm5
    mulsd .Lc_0p3(%rip), %xmm5   /* w1 */
    movsd TMP_STAR+56(%rbp), %xmm6
    mulsd .Lc_0p6(%rip), %xmm6   /* w2 */
    movsd TMP_STAR+64(%rbp), %xmm7
    mulsd .Lc_0p1(%rip), %xmm7   /* w3 */
    movsd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    addsd %xmm7, %xmm8
    /* um = (w1*cm1 + w2*cm2 + w3*cm3)/sum */
    movsd TMP_STAR+24(%rbp), %xmm1 /* cm1 */
    mulsd %xmm5, %xmm1
    movsd TMP_STAR+32(%rbp), %xmm2 /* cm2 */
    mulsd %xmm6, %xmm2
    addsd %xmm2, %xmm1
    movsd TMP_STAR+40(%rbp), %xmm2 /* cm3 */
    mulsd %xmm7, %xmm2
    addsd %xmm2, %xmm1
    divsd %xmm8, %xmm1        /* um */

    /* Apply flattening factor */
    movsd F_VAL(%rbp), %xmm2  /* f */
    movsd .Lc_1p0(%rip), %xmm3
    subsd %xmm2, %xmm3        /* 1-f */
    mulsd %xmm2, %xmm0        /* f*up */
    mulsd %xmm3, %xmm9        /* (1-f)*s2 (but we need s2) */
    /* Actually we need (1-f)*s2, but xmm9 has up */
    /* Let's recompute s2 */
    movsd 0*8(%r12,%r13,8), %xmm4  /* s2 */
    mulsd %xmm3, %xmm4        /* (1-f)*s2 */
    /* f*up was saved in xmm0, but we've overwritten it */
    /* Let's redo this properly */
    movsd F_VAL(%rbp), %xmm2  /* f */
    movsd .Lc_1p0(%rip), %xmm3
    subsd %xmm2, %xmm3        /* 1-f */
    movsd %xmm0, %xmm4
    mulsd %xmm2, %xmm4        /* f*up */
    movsd 0*8(%r12,%r13,8), %xmm5  /* s2 */
    mulsd %xmm3, %xmm5        /* (1-f)*s2 */
    addsd %xmm5, %xmm4        /* up_final */
    movsd %xmm4, %xmm0

    /* Same for um */
    movsd F_VAL(%rbp), %xmm2  /* f */
    movsd .Lc_1p0(%rip), %xmm3
    subsd %xmm2, %xmm3
    mulsd %xmm2, %xmm1        /* f*um */
    movsd 0*8(%r12,%r13,8), %xmm5  /* s2 */
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm1        /* um_final */

    /* Check (up-s2)*(s2-um) <= 0 */
    movsd 0*8(%r12,%r13,8), %xmm2  /* s2 */
    movsd %xmm0, %xmm3
    subsd %xmm2, %xmm3        /* up-s2 */
    movsd %xmm2, %xmm4
    subsd %xmm1, %xmm4        /* s2-um */
    mulsd %xmm4, %xmm3
    pxor %xmm5, %xmm5
    comisd %xmm5, %xmm3
    jg .Lno_clamp
    movsd %xmm2, %xmm1
    movsd %xmm2, %xmm0
.Lno_clamp:

    /* Store qm[v] = um, qp[v] = up */
    movsd %xmm1, QM(%rbp,%r13,8)
    movsd %xmm0, QP(%rbp,%r13,8)

    /* Next v */
    incq %r13
    cmpq $7, %r13
    jl .Lrec_loop

    /* After reconstruct, apply density/pressure clamping */
    movsd SMALLDENS_VAL(%rbp), %xmm0
    movsd QM(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jbe .Lno_clamp_qm_dens
    movsd %xmm0, QM(%rbp)
.Lno_clamp_qm_dens:
    movsd SMALLPRES_VAL(%rbp), %xmm0
    movsd QM+5*8(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jbe .Lno_clamp_qm_pres
    movsd %xmm0, QM+5*8(%rbp)
.Lno_clamp_qm_pres:
    movsd SMALLDENS_VAL(%rbp), %xmm0
    movsd QP(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jbe .Lno_clamp_qp_dens
    movsd %xmm0, QP(%rbp)
.Lno_clamp_qp_dens:
    movsd SMALLPRES_VAL(%rbp), %xmm0
    movsd QP+5*8(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jbe .Lno_clamp_qp_pres
    movsd %xmm0, QP+5*8(%rbp)
.Lno_clamp_qp_pres:

    /* If c >= 0, compute flux */
    cmpq $0, %rbx
    jl .Lskip_flux

    /* Compute flux pointer: F = flux + 5*c */
    movq FLUX_VAL(%rbp), %rax
    imulq $40, %rbx, %rcx
    leaq (%rax,%rcx), %rdi    /* F = flux + 40*c */

    /* ------ Riemann solver ------ */
    /* L = prevp, R = qm */
    leaq PREVP(%rbp), %rsi
    leaq QM(%rbp), %rdx

    /* Determine hll flag: hybrid && (shock[c] || shock[c+1]) */
    movl HYBRID_VAL(%rbp), %eax
    testl %eax, %eax
    je .Lnot_hybrid
    movq SHOCK_VAL(%rbp), %r8
    movq (%r8,%rbx,8), %rax   /* shock[c] */
    testq %rax, %rax
    jne .Lhybrid_flag
    movq 8(%r8,%rbx,8), %rax  /* shock[c+1] */
    testq %rax, %rax
    je .Lnot_hybrid
.Lhybrid_flag:
    movl $1, %r9d
    jmp .Lhybrid_done
.Lnot_hybrid:
    movl $0, %r9d
.Lhybrid_done:

    /* Check tiny: m = min(L[DENS], R[DENS], L[PRES], R[PRES]) */
    movsd (%rsi), %xmm0
    movsd (%rdx), %xmm1
    minsd %xmm1, %xmm0
    movsd 5*8(%rsi), %xmm1
    minsd %xmm1, %xmm0
    movsd 5*8(%rdx), %xmm1
    minsd %xmm1, %xmm0
    movsd TINY_VAL(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jae .Ltiny_ok
    /* Set F to 0 */
    xorps %xmm0, %xmm0
    movl $0, %ecx
.Lzero_flux:
    movsd %xmm0, (%rdi,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jl .Lzero_flux
    jmp .Lriemann_done
.Ltiny_ok:

    /* Compute al, ar */
    movsd 6*8(%rsi), %xmm0
    mulsd 5*8(%rsi), %xmm0
    divsd (%rsi), %xmm0
    sqrtsd %xmm0, %xmm0       /* al */
    movsd 6*8(%rdx), %xmm1
    mulsd 5*8(%rdx), %xmm1
    divsd (%rdx), %xmm1
    sqrtsd %xmm1, %xmm1       /* ar */

    /* sl = min(L[VELX]-al, R[VELX]-ar) */
    movsd 1*8(%rsi), %xmm2
    subsd %xmm0, %xmm2
    movsd 1*8(%rdx), %xmm3
    subsd %xmm1, %xmm3
    minsd %xmm3, %xmm2        /* sl in xmm2 */
    movsd %xmm2, TMP_STAR+72(%rbp) /* save sl */

    /* sr = max(L[VELX]+al, R[VELX]+ar) */
    movsd 1*8(%rsi), %xmm3
    addsd %xmm0, %xmm3
    movsd 1*8(%rdx), %xmm4
    addsd %xmm1, %xmm4
    maxsd %xmm4, %xmm3        /* sr in xmm3 */
    movsd %xmm3, TMP_STAR+80(%rbp) /* save sr */

    /* Compute cons(L, ul) and cons(R, ur) onto stack */
    /* ul[0] = L[DENS] */
    movsd (%rsi), %xmm0
    movsd %xmm0, TMP_UL(%rbp)
    /* ul[1] = L[DENS]*L[VELX] */
    mulsd 1*8(%rsi), %xmm0
    movsd %xmm0, TMP_UL+8(%rbp)
    /* ul[2] = L[DENS]*L[VELY] */
    movsd (%rsi), %xmm0
    mulsd 2*8(%rsi), %xmm0
    movsd %xmm0, TMP_UL+16(%rbp)
    /* ul[3] = L[DENS]*L[VELZ] */
    movsd (%rsi), %xmm0
    mulsd 3*8(%rsi), %xmm0
    movsd %xmm0, TMP_UL+24(%rbp)
    /* ul[4] = 0.5*L[DENS]*(L[VELX]^2+L[VELY]^2+L[VELZ]^2) + L[RHOE] */
    movsd 1*8(%rsi), %xmm0
    mulsd %xmm0, %xmm0
    movsd 2*8(%rsi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 3*8(%rsi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd .Lc_0p5(%rip), %xmm0
    mulsd (%rsi), %xmm0
    addsd 4*8(%rsi), %xmm0
    movsd %xmm0, TMP_UL+32(%rbp)

    /* ur[0] = R[DENS] */
    movsd (%rdx), %xmm0
    movsd %xmm0, TMP_UR(%rbp)
    movsd %xmm0, %xmm4
    /* ur[1] = R[DENS]*R[VELX] */
    mulsd 1*8(%rdx), %xmm0
    movsd %xmm0, TMP_UR+8(%rbp)
    /* ur[2] = R[DENS]*R[VELY] */
    movsd (%rdx), %xmm0
    mulsd 2*8(%rdx), %xmm0
    movsd %xmm0, TMP_UR+16(%rbp)
    /* ur[3] = R[DENS]*R[VELZ] */
    movsd (%rdx), %xmm0
    mulsd 3*8(%rdx), %xmm0
    movsd %xmm0, TMP_UR+24(%rbp)
    /* ur[4] */
    movsd 1*8(%rdx), %xmm0
    mulsd %xmm0, %xmm0
    movsd 2*8(%rdx), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 3*8(%rdx), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd .Lc_0p5(%rip), %xmm0
    mulsd (%rdx), %xmm0
    addsd 4*8(%rdx), %xmm0
    movsd %xmm0, TMP_UR+32(%rbp)

    /* phys(L, ul, fl) */
    movsd 1*8(%rsi), %xmm0   /* L[VELX] */
    movsd TMP_UL(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, TMP_FL(%rbp)
    movsd TMP_UL+8(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, TMP_FL+8(%rbp)
    movsd TMP_UL+16(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, TMP_FL+16(%rbp)
    movsd TMP_UL+24(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, TMP_FL+24(%rbp)
    movsd TMP_UL+32(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, TMP_FL+32(%rbp)
    /* fl[1] += L[PRES] */
    movsd TMP_FL+8(%rbp), %xmm1
    addsd 5*8(%rsi), %xmm1
    movsd %xmm1, TMP_FL+8(%rbp)
    /* fl[4] = (ul[4]+L[PRES])*L[VELX] */
    movsd TMP_UL+32(%rbp), %xmm1
    addsd 5*8(%rsi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, TMP_FL+32(%rbp)

    /* phys(R, ur, fr) */
    movsd 1*8(%rdx), %xmm0   /* R[VELX] */
    movsd TMP_UR(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, TMP_FR(%rbp)
    movsd TMP_UR+8(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, TMP_FR+8(%rbp)
    movsd TMP_UR+16(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, TMP_FR+16(%rbp)
    movsd TMP_UR+24(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, TMP_FR+24(%rbp)
    movsd TMP_UR+32(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, TMP_FR+32(%rbp)
    movsd TMP_FR+8(%rbp), %xmm1
    addsd 5*8(%rdx), %xmm1
    movsd %xmm1, TMP_FR+8(%rbp)
    movsd TMP_UR+32(%rbp), %xmm1
    addsd 5*8(%rdx), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, TMP_FR+32(%rbp)

    /* Decide path based on hll flag */
    testl %r9d, %r9d
    jne .Lhll_mode

    /* Non-HLL mode */
    movsd TMP_STAR+72(%rbp), %xmm2  /* sl */
    xorps %xmm0, %xmm0
    comisd %xmm0, %xmm2
    jb .Lnh_sl_neg
    /* sl >= 0: copy fl */
    movl $0, %ecx
.Lcopy_fl:
    movsd TMP_FL(%rbp,%rcx,8), %xmm0
    movsd %xmm0, (%rdi,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jl .Lcopy_fl
    jmp .Lriemann_done
.Lnh_sl_neg:
    movsd TMP_STAR+80(%rbp), %xmm3  /* sr */
    xorps %xmm0, %xmm0
    comisd %xmm0, %xmm3
    jae .Lnh_mixed
    /* sr < 0: copy fr */
    movl $0, %ecx
.Lcopy_fr:
    movsd TMP_FR(%rbp,%rcx,8), %xmm0
    movsd %xmm0, (%rdi,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jl .Lcopy_fr
    jmp .Lriemann_done
.Lnh_mixed:
    /* Compute contact and pstar */
    /* lm = L[DENS]*(sl - L[VELX]) */
    movsd (%rsi), %xmm0
    movsd 1*8(%rsi), %xmm1
    movsd %xmm2, %xmm5
    subsd %xmm1, %xmm5       /* sl - L[VELX] */
    mulsd %xmm5, %xmm0       /* lm */
    movsd %xmm0, %xmm4
    /* rm = R[DENS]*(sr - R[VELX]) */
    movsd (%rdx), %xmm6
    movsd 1*8(%rdx), %xmm7
    movsd %xmm3, %xmm8
    subsd %xmm7, %xmm8       /* sr - R[VELX] */
    mulsd %xmm8, %xmm6       /* rm */
    /* contact = (rm*R[VELX] - lm*L[VELX] + L[PRES] - R[PRES]) / (rm - lm) */
    movsd %xmm6, %xmm9
    mulsd 1*8(%rdx), %xmm9
    movsd %xmm4, %xmm10
    mulsd 1*8(%rsi), %xmm10
    subsd %xmm10, %xmm9
    addsd 5*8(%rsi), %xmm9
    subsd 5*8(%rdx), %xmm9   /* numerator */
    movsd %xmm6, %xmm10
    subsd %xmm4, %xmm10      /* rm - lm */
    divsd %xmm10, %xmm9      /* contact */
    movsd %xmm9, TMP_STAR+88(%rbp)

    /* pstar = lm*(contact - L[VELX]) + L[PRES] */
    movsd %xmm9, %xmm10
    subsd 1*8(%rsi), %xmm10
    mulsd %xmm4, %xmm10
    addsd 5*8(%rsi), %xmm10
    movsd %xmm10, TMP_STAR+96(%rbp)

    /* If contact >= 0: left star, else right star */
    xorps %xmm0, %xmm0
    comisd %xmm0, %xmm9
    jb .Luse_right

    /* Left star: star(L, ul, sl, contact, pstar, us) */
    /* us[0] = L[DENS]*(sl - L[VELX])/(sl - contact) */
    movsd (%rsi), %xmm0
    movsd 1*8(%rsi), %xmm1
    movsd %xmm2, %xmm5
    subsd %xmm1, %xmm5       /* numer */
    mulsd %xmm5, %xmm0
    movsd %xmm2, %xmm1
    subsd %xmm9, %xmm1       /* denom = sl - contact */
    divsd %xmm1, %xmm0
    movsd %xmm0, TMP_US(%rbp)
    /* us[2] = ul[2]*numer/denom */
    movsd TMP_UL+16(%rbp), %xmm3
    mulsd %xmm5, %xmm3
    divsd %xmm1, %xmm3
    movsd %xmm3, TMP_US+16(%rbp)
    /* us[3] = ul[3]*numer/denom */
    movsd TMP_UL+24(%rbp), %xmm3
    mulsd %xmm5, %xmm3
    divsd %xmm1, %xmm3
    movsd %xmm3, TMP_US+24(%rbp)
    /* us[1] = us[0]*contact */
    mulsd %xmm9, %xmm0
    movsd %xmm0, TMP_US+8(%rbp)
    /* us[4] = (ul[4]*numer + pstar*contact - L[PRES]*L[VELX]) / denom */
    movsd TMP_UL+32(%rbp), %xmm3
    mulsd %xmm5, %xmm3
    movsd TMP_STAR+96(%rbp), %xmm4
    mulsd %xmm9, %xmm4
    addsd %xmm4, %xmm3
    movsd 5*8(%rsi), %xmm4
    mulsd 1*8(%rsi), %xmm4
    subsd %xmm4, %xmm3
    divsd %xmm1, %xmm3
    movsd %xmm3, TMP_US+32(%rbp)

    /* F = fl + sl*(us - ul) */
    movl $0, %ecx
.Lleft_star_loop:
    movsd TMP_FL(%rbp,%rcx,8), %xmm0
    movsd TMP_US(%rbp,%rcx,8), %xmm3
    movsd TMP_UL(%rbp,%rcx,8), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm0, %xmm3
    movsd %xmm3, (%rdi,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jl .Lleft_star_loop
    jmp .Lriemann_done

.Luse_right:
    /* Right star: star(R, ur, sr, contact, pstar, us) */
    movsd (%rdx), %xmm0
    movsd 1*8(%rdx), %xmm1
    movsd %xmm3, %xmm5
    subsd %xmm1, %xmm5       /* numer = sr - R[VELX] */
    mulsd %xmm5, %xmm0
    movsd %xmm3, %xmm1
    subsd %xmm9, %xmm1       /* denom = sr - contact */
    divsd %xmm1, %xmm0
    movsd %xmm0, TMP_US(%rbp)
    movsd TMP_UR+16(%rbp), %xmm3
    mulsd %xmm5, %xmm3
    divsd %xmm1, %xmm3
    movsd %xmm3, TMP_US+16(%rbp)
    movsd TMP_UR+24(%rbp), %xmm3
    mulsd %xmm5, %xmm3
    divsd %xmm1, %xmm3
    movsd %xmm3, TMP_US+24(%rbp)
    mulsd %xmm9, %xmm0
    movsd %xmm0, TMP_US+8(%rbp)
    movsd TMP_UR+32(%rbp), %xmm3
    mulsd %xmm5, %xmm3
    movsd TMP_STAR+96(%rbp), %xmm4
    mulsd %xmm9, %xmm4
    addsd %xmm4, %xmm3
    movsd 5*8(%rdx), %xmm4
    mulsd 1*8(%rdx), %xmm4
    subsd %xmm4, %xmm3
    divsd %xmm1, %xmm3
    movsd %xmm3, TMP_US+32(%rbp)

    /* F = fr + sr*(us - ur) */
    movl $0, %ecx
.Lright_star_loop:
    movsd TMP_FR(%rbp,%rcx,8), %xmm0
    movsd TMP_US(%rbp,%rcx,8), %xmm3
    movsd TMP_UR(%rbp,%rcx,8), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm3, %xmm3
    /* Wait: need sr, save it */
    movsd TMP_STAR+80(%rbp), %xmm5
    mulsd %xmm5, %xmm3
    addsd %xmm0, %xmm3
    movsd %xmm3, (%rdi,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jl .Lright_star_loop
    jmp .Lriemann_done

.Lhll_mode:
    /* HLL mode */
    movsd TMP_STAR+72(%rbp), %xmm2  /* sl */
    xorps %xmm0, %xmm0
    comisd %xmm0, %xmm2
    jbe .Lhll_check_sr
    /* sl > 0: copy fl */
    movl $0, %ecx
.Lhll_copy_fl:
    movsd TMP_FL(%rbp,%rcx,8), %xmm0
    movsd %xmm0, (%rdi,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jl .Lhll_copy_fl
    jmp .Lriemann_done
.Lhll_check_sr:
    movsd TMP_STAR+80(%rbp), %xmm3  /* sr */
    xorps %xmm0, %xmm0
    comisd %xmm0, %xmm3
    jae .Lhll_mixed
    /* sr < 0: copy fr */
    movl $0, %ecx
.Lhll_copy_fr:
    movsd TMP_FR(%rbp,%rcx,8), %xmm0
    movsd %xmm0, (%rdi,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jl .Lhll_copy_fr
    jmp .Lriemann_done
.Lhll_mixed:
    /* F = (sr*fl - sl*fr + sr*sl*(ur-ul))/(sr-sl) */
    movl $0, %ecx
.Lhll_loop:
    movsd %xmm3, %xmm0
    mulsd TMP_FL(%rbp,%rcx,8), %xmm0
    movsd %xmm2, %xmm1
    mulsd TMP_FR(%rbp,%rcx,8), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm3, %xmm1
    mulsd %xmm2, %xmm1
    movsd TMP_UR(%rbp,%rcx,8), %xmm4
    subsd TMP_UL(%rbp,%rcx,8), %xmm4
    mulsd %xmm4, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm3, %xmm1
    subsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, (%rdi,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jl .Lhll_loop

.Lriemann_done:
    /* Apply cvisc if non-zero */
    movsd CVISC_VAL(%rbp), %xmm0
    pxor %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .Lskip_cvisc

    /* Compute d = a[VELX] - b[VELX] where a = Q(c-1,0), b = Q(c,0) */
    movsd -7*8(%r12), %xmm1  /* Q(c-1,VELX) */
    movsd 1*8(%r12), %xmm2   /* Q(c,VELX) */
    subsd %xmm2, %xmm1       /* d */
    xorps %xmm2, %xmm2
    comisd %xmm2, %xmm1
    jle .Lskip_cvisc
    /* nu = cvisc * d */
    mulsd %xmm0, %xmm1       /* nu */
    movsd %xmm1, TMP_STAR+104(%rbp) /* save nu */

    /* Compute ua and ub for a = Q(c-1,0), b = Q(c,0) */
    leaq -7*8(%r12), %r8     /* a pointer */
    movq %r12, %r9           /* b pointer */

    /* ua[0] = a[DENS] */
    movsd (%r8), %xmm0
    movsd %xmm0, TMP_US(%rbp)
    /* ua[1] = a[DENS]*a[VELX] */
    mulsd 1*8(%r8), %xmm0
    movsd %xmm0, TMP_US+8(%rbp)
    /* ua[2] = a[DENS]*a[VELY] */
    movsd (%r8), %xmm0
    mulsd 2*8(%r8), %xmm0
    movsd %xmm0, TMP_US+16(%rbp)
    /* ua[3] = a[DENS]*a[VELZ] */
    movsd (%r8), %xmm0
    mulsd 3*8(%r8), %xmm0
    movsd %xmm0, TMP_US+24(%rbp)
    /* ua[4] = 0.5*a[DENS]*(a[VELX]^2+a[VELY]^2+a[VELZ]^2) + a[RHOE] */
    movsd 1*8(%r8), %xmm0
    mulsd %xmm0, %xmm0
    movsd 2*8(%r8), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm0
    movsd 3*8(%r8), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm0
    mulsd .Lc_0p5(%rip), %xmm0
    mulsd (%r8), %xmm0
    addsd 4*8(%r8), %xmm0
    movsd %xmm0, TMP_US+32(%rbp)

    /* ub[0] = b[DENS] */
    movsd (%r9), %xmm0
    movsd %xmm0, TMP_UL(%rbp)
    movsd (%r9), %xmm0
    mulsd 1*8(%r9), %xmm0
    movsd %xmm0, TMP_UL+8(%rbp)
    movsd (%r9), %xmm0
    mulsd 2*8(%r9), %xmm0
    movsd %xmm0, TMP_UL+16(%rbp)
    movsd (%r9), %xmm0
    mulsd 3*8(%r9), %xmm0
    movsd %xmm0, TMP_UL+24(%rbp)
    movsd 1*8(%r9), %xmm0
    mulsd %xmm0, %xmm0
    movsd 2*8(%r9), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm0
    movsd 3*8(%r9), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm0
    mulsd .Lc_0p5(%rip), %xmm0
    mulsd (%r9), %xmm0
    addsd 4*8(%r9), %xmm0
    movsd %xmm0, TMP_UL+32(%rbp)

    /* F += nu * (ua - ub) */
    movsd TMP_STAR+104(%rbp), %xmm1  /* nu */
    movl $0, %ecx
.Lcvisc_loop:
    movsd TMP_US(%rbp,%rcx,8), %xmm0
    subsd TMP_UL(%rbp,%rcx,8), %xmm0
    mulsd %xmm1, %xmm0
    movsd (%rdi,%rcx,8), %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm2, (%rdi,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jl .Lcvisc_loop
.Lskip_cvisc:

.Lskip_flux:
    /* Copy qp to prevp */
    movl $0, %eax
.Lcopy_prevp:
    movsd QP(%rbp,%rax,8), %xmm0
    movsd %xmm0, PREVP(%rbp,%rax,8)
    incq %rax
    cmpq $7, %rax
    jl .Lcopy_prevp

    /* Increment c */
    incq %rbx
    movq N_VAL(%rbp), %rax
    cmpq %rax, %rbx
    jle .Lloop_c

    /* Epilogue */
    movq SAVE_RBX(%rbp), %rbx
    movq SAVE_R12(%rbp), %r12
    movq SAVE_R13(%rbp), %r13
    movq SAVE_R14(%rbp), %r14
    movq SAVE_R15(%rbp), %r15
    movq %rbp, %rsp
    popq %rbp
    ret

.end
