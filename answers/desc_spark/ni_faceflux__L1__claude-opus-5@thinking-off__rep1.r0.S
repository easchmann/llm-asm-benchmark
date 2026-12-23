/* ni_faceflux: WENO5 reconstruction + HLLC/HLL Riemann flux + artificial viscosity
 *
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                  double tiny, double smalldens, double smallpres, double cvisc,
 *                  double *flux)
 *
 * Integer args: rdi=n, rsi=q, rdx=shock, rcx=hybrid, r8=flux (5th int arg)
 * FP args:      xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc
 *
 * q layout: 7 doubles per cell, cell i at q + 56*(i+3)
 * shock:    shock[i+1] for cell i  ->  (shock)[i+1]
 * flux:     5 doubles per face, face f at flux + 40*f
 *
 * AT&T syntax, GNU as, SysV AMD64. SSE2/AVX/AVX2 only (no AVX-512).
 */

    .text
    .p2align 4
    .globl ni_faceflux
    .type ni_faceflux, @function

/* ---- stack frame layout (relative to %rbp) ---- */
/*  -8   .. -64 : saved callee regs area handled by push                  */
/*  frame via rsp with fixed offsets below (rbp-based)                    */
#define F_TINY       -16
#define F_SMALLDENS  -24
#define F_SMALLPRES  -32
#define F_CVISC      -40
#define F_N          -48
#define F_Q          -56
#define F_SHOCK      -64
#define F_HYBRID     -72
#define F_FLUX       -80
#define F_FLAT       -88
/* 7-double blocks */
#define F_PREVR     -160     /* prev_right[7] : -160 .. -105 */
#define F_CURL      -224     /* cur_left[7]   : -224 .. -169 */
#define F_CURR      -288     /* cur_right[7]  : -288 .. -233 */
/* 5-double flux accumulators */
#define F_FL        -336     /* F_L[5] */
#define F_FR        -384     /* F_R[5] */
#define F_UL        -432     /* U_L[5] */
#define F_UR        -480     /* U_R[5] */
#define F_FF        -528     /* result F[5] */
/* misc scratch */
#define F_SL        -536
#define F_SR        -544
#define F_C         -552     /* current cell index */
#define F_S0        -560     /* stencil scratch */
#define F_S1        -568
#define F_S2        -576
#define F_S3        -584
#define F_S4        -592
#define F_TMP0      -600
#define F_TMP1      -608
#define F_QS        -616
#define F_PS        -624
#define F_KBASE     -632     /* pointer to chosen K state */
#define F_SSTAR     -640
#define F_UKBASE    -648     /* pointer to U_K */
#define F_FKBASE    -656     /* pointer to F_K */

#define FRAMESZ  720

ni_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $FRAMESZ, %rsp

    /* stash arguments */
    movq    %rdi, F_N(%rbp)
    movq    %rsi, F_Q(%rbp)
    movq    %rdx, F_SHOCK(%rbp)
    movq    %rcx, F_HYBRID(%rbp)
    movq    %r8,  F_FLUX(%rbp)
    vmovsd  %xmm0, F_TINY(%rbp)
    vmovsd  %xmm1, F_SMALLDENS(%rbp)
    vmovsd  %xmm2, F_SMALLPRES(%rbp)
    vmovsd  %xmm3, F_CVISC(%rbp)

    /* main loop over cells c = -1 .. n */
    movq    $-1, %rbx                 /* rbx = c */

.Lcell_loop:
    movq    %rbx, F_C(%rbp)

    /* ================= STEP 1: flattening coefficient ================= */
    /* base pointer of cell c: q + 56*(c+3) */
    movq    %rbx, %rax
    addq    $3, %rax
    imulq   $56, %rax, %rax
    addq    F_Q(%rbp), %rax
    movq    %rax, %r12                /* r12 = &q[cell c] */

    /* d1 = |p[c+1] - p[c-1]| ; p offset = 32 */
    vmovsd  56+32(%r12), %xmm0
    vsubsd  -56+32(%r12), %xmm0, %xmm0
    vandpd  .LCabsmask(%rip), %xmm0, %xmm0     /* xmm0 = d1 */
    /* d2 = |p[c+2] - p[c-2]| */
    vmovsd  112+32(%r12), %xmm1
    vsubsd  -112+32(%r12), %xmm1, %xmm1
    vandpd  .LCabsmask(%rip), %xmm1, %xmm1     /* xmm1 = d2 */

    /* b = d1 / max(d2, 1e-99) */
    vmaxsd  .LC1em99(%rip), %xmm1, %xmm1
    vdivsd  %xmm1, %xmm0, %xmm2                /* xmm2 = b */
    /* z = d1 / (gamma[c]*p[c]) ; gamma offset 40 */
    vmovsd  40(%r12), %xmm3
    vmulsd  32(%r12), %xmm3, %xmm3
    vdivsd  %xmm3, %xmm0, %xmm3                /* xmm3 = z */

    /* a = max(0, min(1, (0.85 - b)/0.10)) */
    vmovsd  .LC085(%rip), %xmm4
    vsubsd  %xmm2, %xmm4, %xmm4
    vdivsd  .LC010(%rip), %xmm4, %xmm4
    vminsd  .LC1(%rip), %xmm4, %xmm4
    vxorpd  %xmm5, %xmm5, %xmm5
    vmaxsd  %xmm5, %xmm4, %xmm4                /* xmm4 = a */

    /* g = 1 ; if u[c+1] < u[c] : g = max(a, min(1, (0.75 - z)/0.50)) */
    vmovsd  .LC1(%rip), %xmm6                  /* g = 1 */
    vmovsd  56+8(%r12), %xmm7                  /* u[c+1] */
    vmovsd  8(%r12), %xmm8                     /* u[c]   */
    vcomisd %xmm7, %xmm8                       /* compare u[c] vs u[c+1] */
    jbe     .Lflat_no                          /* if !(u[c] > u[c+1]) skip */
    vmovsd  .LC075(%rip), %xmm9
    vsubsd  %xmm3, %xmm9, %xmm9
    vdivsd  .LC050(%rip), %xmm9, %xmm9
    vminsd  .LC1(%rip), %xmm9, %xmm9
    vmaxsd  %xmm4, %xmm9, %xmm6                /* g */
.Lflat_no:
    vminsd  .LC1(%rip), %xmm6, %xmm6
    vmovsd  %xmm6, F_FLAT(%rbp)

    /* ================= STEP 2: WENO face states ================= */
    xorl    %r13d, %r13d              /* k = 0 */
.Lvar_loop:
    /* load stencil s0..s4 = var k of cells c-2..c+2 */
    leaq    (%r12,%r13,8), %r14       /* &q[cell c][k] */
    vmovsd  -112(%r14), %xmm10        /* s0 */
    vmovsd  -56(%r14),  %xmm11        /* s1 */
    vmovsd  0(%r14),    %xmm12        /* s2 */
    vmovsd  56(%r14),   %xmm13        /* s3 */
    vmovsd  112(%r14),  %xmm14        /* s4 */

    vmovsd  %xmm10, F_S0(%rbp)
    vmovsd  %xmm11, F_S1(%rbp)
    vmovsd  %xmm12, F_S2(%rbp)
    vmovsd  %xmm13, F_S3(%rbp)
    vmovsd  %xmm14, F_S4(%rbp)

    /* ---- smoothness indicators ---- */
    /* b1 = 13/12*(s0 - 2*s1 + s2)^2 + 0.25*(s0 - 4*s1 + 3*s2)^2 */
    vmovsd  %xmm10, %xmm0
    vmovsd  .LC2(%rip), %xmm1
    vmulsd  %xmm11, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm12, %xmm0, %xmm0
    vmulsd  %xmm0, %xmm0, %xmm0                /* t1^2 */
    vmulsd  .LC13d12(%rip), %xmm0, %xmm0

    vmovsd  %xmm10, %xmm1
    vmovsd  .LC4(%rip), %xmm2
    vmulsd  %xmm11, %xmm2, %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    vmovsd  .LC3(%rip), %xmm2
    vmulsd  %xmm12, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vmulsd  .LC025(%rip), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm5                /* xmm5 = b1 */

    /* b2 = 13/12*(s1 - 2*s2 + s3)^2 + 0.25*(s1 - s3)^2 */
    vmovsd  %xmm11, %xmm0
    vmovsd  .LC2(%rip), %xmm1
    vmulsd  %xmm12, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm13, %xmm0, %xmm0
    vmulsd  %xmm0, %xmm0, %xmm0
    vmulsd  .LC13d12(%rip), %xmm0, %xmm0
    vmovsd  %xmm11, %xmm1
    vsubsd  %xmm13, %xmm1, %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vmulsd  .LC025(%rip), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm6                /* xmm6 = b2 */

    /* b3 = 13/12*(s2 - 2*s3 + s4)^2 + 0.25*(3*s2 - 4*s3 + s4)^2 */
    vmovsd  %xmm12, %xmm0
    vmovsd  .LC2(%rip), %xmm1
    vmulsd  %xmm13, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm14, %xmm0, %xmm0
    vmulsd  %xmm0, %xmm0, %xmm0
    vmulsd  .LC13d12(%rip), %xmm0, %xmm0
    vmovsd  .LC3(%rip), %xmm1
    vmulsd  %xmm12, %xmm1, %xmm1
    vmovsd  .LC4(%rip), %xmm2
    vmulsd  %xmm13, %xmm2, %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm14, %xmm1, %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vmulsd  .LC025(%rip), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm7                /* xmm7 = b3 */

    /* tau = |b1 - b3| */
    vmovsd  %xmm5, %xmm0
    vsubsd  %xmm7, %xmm0, %xmm0
    vandpd  .LCabsmask(%rip), %xmm0, %xmm0     /* tau */

    /* ck = 1 + tau/(bk + 1e-36) */
    vmovsd  .LC1em36(%rip), %xmm1
    vmovsd  .LC1(%rip), %xmm2

    vaddsd  %xmm1, %xmm5, %xmm3
    vdivsd  %xmm3, %xmm0, %xmm3
    vaddsd  %xmm2, %xmm3, %xmm8                /* c1 */
    vaddsd  %xmm1, %xmm6, %xmm3
    vdivsd  %xmm3, %xmm0, %xmm3
    vaddsd  %xmm2, %xmm3, %xmm9                /* c2 */
    vaddsd  %xmm1, %xmm7, %xmm3
    vdivsd  %xmm3, %xmm0, %xmm3
    vaddsd  %xmm2, %xmm3, %xmm10               /* c3 */

    /* ---- candidate stencil values ---- */
    /* reload s values (xmm10..14 clobbered partly) */
    vmovsd  F_S0(%rbp), %xmm0
    vmovsd  F_S1(%rbp), %xmm1
    vmovsd  F_S2(%rbp), %xmm2
    vmovsd  F_S3(%rbp), %xmm3
    vmovsd  F_S4(%rbp), %xmm4

    /* R1 = (2*s0 - 7*s1 + 11*s2)/6 */
    vmovsd  .LC2(%rip), %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5
    vmovsd  .LC7(%rip), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vsubsd  %xmm6, %xmm5, %xmm5
    vmovsd  .LC11(%rip), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vdivsd  .LC6(%rip), %xmm5, %xmm11          /* R1 */

    /* R2 = (-s1 + 5*s2 + 2*s3)/6 */
    vxorpd  %xmm5, %xmm5, %xmm5
    vsubsd  %xmm1, %xmm5, %xmm5
    vmovsd  .LC5(%rip), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  .LC2(%rip), %xmm6
    vmulsd  %xmm3, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vdivsd  .LC6(%rip), %xmm5, %xmm12          /* R2 */

    /* R3 = (2*s2 + 5*s3 - s4)/6 */
    vmovsd  .LC2(%rip), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vmovsd  .LC5(%rip), %xmm6
    vmulsd  %xmm3, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vsubsd  %xmm4, %xmm5, %xmm5
    vdivsd  .LC6(%rip), %xmm5, %xmm13          /* R3 */

    /* right weights: (0.1,0.6,0.3)*ck normalized */
    vmovsd  .LC01(%rip), %xmm5
    vmulsd  %xmm8,  %xmm5, %xmm5               /* w1 */
    vmovsd  .LC06(%rip), %xmm6
    vmulsd  %xmm9,  %xmm6, %xmm6               /* w2 */
    vmovsd  .LC03(%rip), %xmm7
    vmulsd  %xmm10, %xmm7, %xmm7               /* w3 */
    vaddsd  %xmm6, %xmm5, %xmm14
    vaddsd  %xmm7, %xmm14, %xmm14              /* sum */
    vdivsd  %xmm14, %xmm5, %xmm5
    vdivsd  %xmm14, %xmm6, %xmm6
    vdivsd  %xmm14, %xmm7, %xmm7
    vmulsd  %xmm11, %xmm5, %xmm15
    vmulsd  %xmm12, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm15, %xmm15
    vmulsd  %xmm13, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm15, %xmm15              /* r (raw) */
    vmovsd  %xmm15, F_TMP0(%rbp)               /* stash r */

    /* L1 = (-s0 + 5*s1 + 2*s2)/6 */
    vxorpd  %xmm5, %xmm5, %xmm5
    vsubsd  %xmm0, %xmm5, %xmm5
    vmovsd  .LC5(%rip), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  .LC2(%rip), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vdivsd  .LC6(%rip), %xmm5, %xmm11          /* L1 */

    /* L2 = (2*s1 + 5*s2 - s3)/6 */
    vmovsd  .LC2(%rip), %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5
    vmovsd  .LC5(%rip), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vsubsd  %xmm3, %xmm5, %xmm5
    vdivsd  .LC6(%rip), %xmm5, %xmm12          /* L2 */

    /* L3 = (11*s2 - 7*s3 + 2*s4)/6 */
    vmovsd  .LC11(%rip), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vmovsd  .LC7(%rip), %xmm6
    vmulsd  %xmm3, %xmm6, %xmm6
    vsubsd  %xmm6, %xmm5, %xmm5
    vmovsd  .LC2(%rip), %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vdivsd  .LC6(%rip), %xmm5, %xmm13          /* L3 */

    /* left weights: (0.3,0.6,0.1)*ck normalized */
    vmovsd  .LC03(%rip), %xmm5
    vmulsd  %xmm8,  %xmm5, %xmm5
    vmovsd  .LC06(%rip), %xmm6
    vmulsd  %xmm9,  %xmm6, %xmm6
    vmovsd  .LC01(%rip), %xmm7
    vmulsd  %xmm10, %xmm7, %xmm7
    vaddsd  %xmm6, %xmm5, %xmm14
    vaddsd  %xmm7, %xmm14, %xmm14
    vdivsd  %xmm14, %xmm5, %xmm5
    vdivsd  %xmm14, %xmm6, %xmm6
    vdivsd  %xmm14, %xmm7, %xmm7
    vmulsd  %xmm11, %xmm5, %xmm8
    vmulsd  %xmm12, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm8, %xmm8
    vmulsd  %xmm13, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm8, %xmm8                /* l (raw) */

    /* flattening blend: l = flat*l + (1-flat)*s2 ; r likewise */
    vmovsd  F_FLAT(%rbp), %xmm9
    vmovsd  .LC1(%rip), %xmm10
    vsubsd  %xmm9, %xmm10, %xmm10              /* 1 - flat */
    vmulsd  %xmm10, %xmm2, %xmm11              /* (1-flat)*s2 */

    vmulsd  %xmm9, %xmm8, %xmm8
    vaddsd  %xmm11, %xmm8, %xmm8               /* l */
    vmovsd  F_TMP0(%rbp), %xmm15
    vmulsd  %xmm9, %xmm15, %xmm15
    vaddsd  %xmm11, %xmm15, %xmm15             /* r */

    /* monotonicity: if (r - s2)*(s2 - l) <= 0 -> l = r = s2 */
    vmovsd  %xmm15, %xmm5
    vsubsd  %xmm2, %xmm5, %xmm5                /* r - s2 */
    vmovsd  %xmm2, %xmm6
    vsubsd  %xmm8, %xmm6, %xmm6                /* s2 - l */
    vmulsd  %xmm6, %xmm5, %xmm5
    vxorpd  %xmm7, %xmm7, %xmm7
    vcomisd %xmm7, %xmm5                       /* prod vs 0 */
    ja      .Lmono_ok
    /* also catches NaN (PF set -> ja not taken) */
    vmovsd  %xmm2, %xmm8
    vmovsd  %xmm2, %xmm15
.Lmono_ok:

    /* store into cur_left[k], cur_right[k] */
    leaq    F_CURL(%rbp), %rax
    vmovsd  %xmm8, (%rax,%r13,8)
    leaq    F_CURR(%rbp), %rax
    vmovsd  %xmm15, (%rax,%r13,8)

    incq    %r13
    cmpq    $7, %r13
    jl      .Lvar_loop

    /* floors: rho >= smalldens (index 0), p >= smallpres (index 4) */
    vmovsd  F_SMALLDENS(%rbp), %xmm0
    vmovsd  F_SMALLPRES(%rbp), %xmm1

    vmovsd  F_CURL+0(%rbp), %xmm2
    vmaxsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, F_CURL+0(%rbp)
    vmovsd  F_CURL+32(%rbp), %xmm2
    vmaxsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, F_CURL+32(%rbp)

    vmovsd  F_CURR+0(%rbp), %xmm2
    vmaxsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, F_CURR+0(%rbp)
    vmovsd  F_CURR+32(%rbp), %xmm2
    vmaxsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, F_CURR+32(%rbp)

    /* ================= STEP 3/4: flux for face c (if c >= 0) ========== */
    movq    F_C(%rbp), %rbx
    testq   %rbx, %rbx
    js      .Lno_face                 /* c == -1: no face yet */

    /* L = prev_right (cell c-1), R = cur_left (cell c) */
    leaq    F_PREVR(%rbp), %r14       /* L */
    leaq    F_CURL(%rbp),  %r15       /* R */

    /* zero out F accumulator first (used by the "below tiny" path too) */
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, F_FF+0(%rbp)
    vmovsd  %xmm0, F_FF+8(%rbp)
    vmovsd  %xmm0, F_FF+16(%rbp)
    vmovsd  %xmm0, F_FF+24(%rbp)
    vmovsd  %xmm0, F_FF+32(%rbp)

    /* if min(rho_L, rho_R, p_L, p_R) < tiny -> F = 0 */
    vmovsd  0(%r14),  %xmm1
    vminsd  0(%r15),  %xmm1, %xmm1
    vminsd  32(%r14), %xmm1, %xmm1
    vminsd  32(%r15), %xmm1, %xmm1
    vmovsd  F_TINY(%rbp), %xmm2
    vcomisd %xmm2, %xmm1
    jb      .Lvisc                    /* below tiny: keep F = 0 */

    /* ---- sound speeds and wave speeds ---- */
    /* c_L = sqrt(gamma_L*p_L/rho_L) */
    vmovsd  40(%r14), %xmm0
    vmulsd  32(%r14), %xmm0, %xmm0
    vdivsd  0(%r14),  %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0                /* cL */
    vmovsd  40(%r15), %xmm1
    vmulsd  32(%r15), %xmm1, %xmm1
    vdivsd  0(%r15),  %xmm1, %xmm1
    vsqrtsd %xmm1, %xmm1, %xmm1                /* cR */

    vmovsd  8(%r14), %xmm2                     /* uL */
    vmovsd  8(%r15), %xmm3                     /* uR */

    /* SL = min(uL - cL, uR - cR) */
    vmovsd  %xmm2, %xmm4
    vsubsd  %xmm0, %xmm4, %xmm4
    vmovsd  %xmm3, %xmm5
    vsubsd  %xmm1, %xmm5, %xmm5
    vminsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, F_SL(%rbp)
    /* SR = max(uL + cL, uR + cR) */
    vmovsd  %xmm2, %xmm4
    vaddsd  %xmm0, %xmm4, %xmm4
    vmovsd  %xmm3, %xmm5
    vaddsd  %xmm1, %xmm5, %xmm5
    vmaxsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, F_SR(%rbp)

    /* ---- conserved states and physical fluxes for L and R ---- */
    leaq    F_UL(%rbp), %rdi
    leaq    F_FL(%rbp), %rsi
    movq    %r14, %rax
    call_build_L:
    /* inline: build U and F from state at %rax into %rdi (U), %rsi (F) */
    vmovsd  0(%rax),  %xmm8                    /* rho */
    vmovsd  8(%rax),  %xmm9                    /* u */
    vmovsd  16(%rax), %xmm10                   /* v */
    vmovsd  24(%rax), %xmm11                   /* w */
    vmovsd  32(%rax), %xmm12                   /* p */
    vmovsd  48(%rax), %xmm13                   /* re */
    /* U0..U4 */
    vmovsd  %xmm8, 0(%rdi)
    vmulsd  %xmm9,  %xmm8, %xmm0
    vmovsd  %xmm0, 8(%rdi)
    vmulsd  %xmm10, %xmm8, %xmm1
    vmovsd  %xmm1, 16(%rdi)
    vmulsd  %xmm11, %xmm8, %xmm2
    vmovsd  %xmm2, 24(%rdi)
    vmulsd  %xmm9,  %xmm9, %xmm3
    vmulsd  %xmm10, %xmm10, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmulsd  %xmm11, %xmm11, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmulsd  %xmm8, %xmm3, %xmm3
    vmulsd  .LC05(%rip), %xmm3, %xmm3
    vaddsd  %xmm13, %xmm3, %xmm3               /* U4 */
    vmovsd  %xmm3, 32(%rdi)
    /* F = U*u, F1 += p, F4 = (U4 + p)*u */
    vmovsd  0(%rdi), %xmm4
    vmulsd  %xmm9, %xmm4, %xmm4
    vmovsd  %xmm4, 0(%rsi)
    vmovsd  8(%rdi), %xmm4
    vmulsd  %xmm9, %xmm4, %xmm4
    vaddsd  %xmm12, %xmm4, %xmm4
    vmovsd  %xmm4, 8(%rsi)
    vmovsd  16(%rdi), %xmm4
    vmulsd  %xmm9, %xmm4, %xmm4
    vmovsd  %xmm4, 16(%rsi)
    vmovsd  24(%rdi), %xmm4
    vmulsd  %xmm9, %xmm4, %xmm4
    vmovsd  %xmm4, 24(%rsi)
    vmovsd  %xmm3, %xmm4
    vaddsd  %xmm12, %xmm4, %xmm4
    vmulsd  %xmm9, %xmm4, %xmm4
    vmovsd  %xmm4, 32(%rsi)

    /* same for R */
    leaq    F_UR(%rbp), %rdi
    leaq    F_FR(%rbp), %rsi
    movq    %r15, %rax
    vmovsd  0(%rax),  %xmm8
    vmovsd  8(%rax),  %xmm9
    vmovsd  16(%rax), %xmm10
    vmovsd  24(%rax), %xmm11
    vmovsd  32(%rax), %xmm12
    vmovsd  48(%rax), %xmm13
    vmovsd  %xmm8, 0(%rdi)
    vmulsd  %xmm9,  %xmm8, %xmm0
    vmovsd  %xmm0, 8(%rdi)
    vmulsd  %xmm10, %xmm8, %xmm1
    vmovsd  %xmm1, 16(%rdi)
    vmulsd  %xmm11, %xmm8, %xmm2
    vmovsd  %xmm2, 24(%rdi)
    vmulsd  %xmm9,  %xmm9, %xmm3
    vmulsd  %xmm10, %xmm10, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmulsd  %xmm11, %xmm11, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmulsd  %xmm8, %xmm3, %xmm3
    vmulsd  .LC05(%rip), %xmm3, %xmm3
    vaddsd  %xmm13, %xmm3, %xmm3
    vmovsd  %xmm3, 32(%rdi)
    vmovsd  0(%rdi), %xmm4
    vmulsd  %xmm9, %xmm4, %xmm4
    vmovsd  %xmm4, 0(%rsi)
    vmovsd  8(%rdi), %xmm4
    vmulsd  %xmm9, %xmm4, %xmm4
    vaddsd  %xmm12, %xmm4, %xmm4
    vmovsd  %xmm4, 8(%rsi)
    vmovsd  16(%rdi), %xmm4
    vmulsd  %xmm9, %xmm4, %xmm4
    vmovsd  %xmm4, 16(%rsi)
    vmovsd  24(%rdi), %xmm4
    vmulsd  %xmm9, %xmm4, %xmm4
    vmovsd  %xmm4, 24(%rsi)
    vmovsd  %xmm3, %xmm4
    vaddsd  %xmm12, %xmm4, %xmm4
    vmulsd  %xmm9, %xmm4, %xmm4
    vmovsd  %xmm4, 32(%rsi)

    /* ---- select solver branch ---- */
    movq    F_HYBRID(%rbp), %rax
    testq   %rax, %rax
    jz      .Lhllc
    /* shock of cell f-1 (= shock[f]) or cell f (= shock[f+1]) */
    movq    F_SHOCK(%rbp), %rax
    movq    (%rax,%rbx,8), %rcx        /* shock[c]   == cell c-1 */
    movq    8(%rax,%rbx,8), %rdx       /* shock[c+1] == cell c   */
    orq     %rdx, %rcx
    jz      .Lhllc

    /* ---------- HLL branch ---------- */
    vmovsd  F_SL(%rbp), %xmm0
    vxorpd  %xmm2, %xmm2, %xmm2
    vcomisd %xmm2, %xmm0
    ja      .Luse_FL                   /* SL > 0 */
    vmovsd  F_SR(%rbp), %xmm1
    vcomisd %xmm2, %xmm1
    jb      .Luse_FR                   /* SR < 0 */

    /* F = (SR*FL - SL*FR + SR*SL*(UR - UL)) / (SR - SL) */
    vmovsd  F_SL(%rbp), %xmm0          /* SL */
    vmovsd  F_SR(%rbp), %xmm1          /* SR */
    vmovsd  %xmm1, %xmm2
    vsubsd  %xmm0, %xmm2, %xmm2        /* SR - SL */
    vmulsd  %xmm0, %xmm1, %xmm3        /* SR*SL */
    xorl    %eax, %eax
.Lhll_loop:
    leaq    F_FL(%rbp), %rcx
    vmovsd  (%rcx,%rax,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4        /* SR*FL */
    leaq    F_FR(%rbp), %rcx
    vmovsd  (%rcx,%rax,8), %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5        /* SL*FR */
    vsubsd  %xmm5, %xmm4, %xmm4
    leaq    F_UR(%rbp), %rcx
    vmovsd  (%rcx,%rax,8), %xmm6
    leaq    F_UL(%rbp), %rcx
    vsubsd  (%rcx,%rax,8), %xmm6, %xmm6
    vmulsd  %xmm3, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm4, %xmm4
    vdivsd  %xmm2, %xmm4, %xmm4
    leaq    F_FF(%rbp), %rcx
    vmovsd  %xmm4, (%rcx,%rax,8)
    incq    %rax
    cmpq    $5, %rax
    jl      .Lhll_loop
    jmp     .Lvisc

.Luse_FL:
    leaq    F_FL(%rbp), %rcx
    jmp     .Lcopy_F
.Luse_FR:
    leaq    F_FR(%rbp), %rcx
.Lcopy_F:
    vmovsd  0(%rcx),  %xmm0
    vmovsd  %xmm0, F_FF+0(%rbp)
    vmovsd  8(%rcx),  %xmm0
    vmovsd  %xmm0, F_FF+8(%rbp)
    vmovsd  16(%rcx), %xmm0
    vmovsd  %xmm0, F_FF+16(%rbp)
    vmovsd  24(%rcx), %xmm0
    vmovsd  %xmm0, F_FF+24(%rbp)
    vmovsd  32(%rcx), %xmm0
    vmovsd  %xmm0, F_FF+32(%rbp)
    jmp     .Lvisc

    /* ---------- HLLC branch ---------- */
.Lhllc:
    vxorpd  %xmm2, %xmm2, %xmm2
    vmovsd  F_SL(%rbp), %xmm0
    vcomisd %xmm2, %xmm0
    jae     .Luse_FL                   /* SL >= 0 */
    vmovsd  F_SR(%rbp), %xmm1
    vcomisd %xmm2, %xmm1
    jb      .Luse_FR                   /* SR < 0 */

    /* lm = rho_L*(SL - uL) ; rm = rho_R*(SR - uR) */
    vmovsd  F_SL(%rbp), %xmm0
    vsubsd  8(%r14), %xmm0, %xmm0
    vmulsd  0(%r14), %xmm0, %xmm0              /* lm */
    vmovsd  F_SR(%rbp), %xmm1
    vsubsd  8(%r15), %xmm1, %xmm1
    vmulsd  0(%r15), %xmm1, %xmm1              /* rm */

    /* qs = (rm*uR - lm*uL + pL - pR)/(rm - lm) */
    vmovsd  8(%r15), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3                /* rm*uR */
    vmovsd  8(%r14), %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4                /* lm*uL */
    vsubsd  %xmm4, %xmm3, %xmm3
    vaddsd  32(%r14), %xmm3, %xmm3
    vsubsd  32(%r15), %xmm3, %xmm3
    vmovsd  %xmm1, %xmm5
    vsubsd  %xmm0, %xmm5, %xmm5                /* rm - lm */
    vdivsd  %xmm5, %xmm3, %xmm3                /* qs */
    vmovsd  %xmm3, F_QS(%rbp)

    /* ps = lm*(qs - uL) + pL */
    vmovsd  %xmm3, %xmm6
    vsubsd  8(%r14), %xmm6, %xmm6
    vmulsd  %xmm0, %xmm6, %xmm6
    vaddsd  32(%r14), %xmm6, %xmm6
    vmovsd  %xmm6, F_PS(%rbp)

    /* choose K: qs >= 0 -> L,SL  else R,SR */
    vxorpd  %xmm7, %xmm7, %xmm7
    vcomisd %xmm7, %xmm3
    jb      .Lpick_R
    movq    %r14, F_KBASE(%rbp)
    leaq    F_UL(%rbp), %rax
    movq    %rax, F_UKBASE(%rbp)
    leaq    F_FL(%rbp), %rax
    movq    %rax, F_FKBASE(%rbp)
    vmovsd  F_SL(%rbp), %xmm8
    jmp     .Lpicked
.Lpick_R:
    movq    %r15, F_KBASE(%rbp)
    leaq    F_UR(%rbp), %rax
    movq    %rax, F_UKBASE(%rbp)
    leaq    F_FR(%rbp), %rax
    movq    %rax, F_FKBASE(%rbp)
    vmovsd  F_SR(%rbp), %xmm8
.Lpicked:
    vmovsd  %xmm8, F_SSTAR(%rbp)

    movq    F_KBASE(%rbp),  %r8        /* primitive K */
    movq    F_UKBASE(%rbp), %r9        /* U_K */
    movq    F_FKBASE(%rbp), %r10       /* F_K */

    /* nk = S - u_K ; dk = S - qs */
    vmovsd  F_SSTAR(%rbp), %xmm0
    vsubsd  8(%r8), %xmm0, %xmm0               /* nk */
    vmovsd  F_SSTAR(%rbp), %xmm1
    vsubsd  F_QS(%rbp), %xmm1, %xmm1           /* dk */

    /* ratio = rho_K*nk/dk */
    vmovsd  0(%r8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vdivsd  %xmm1, %xmm2, %xmm2                /* Us0 */
    /* Us1 = Us0*qs */
    vmovsd  %xmm2, %xmm3
    vmulsd  F_QS(%rbp), %xmm3, %xmm3
    /* Us2 = U_K[2]*nk/dk ; Us3 = U_K[3]*nk/dk */
    vmovsd  16(%r9), %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    vdivsd  %xmm1, %xmm4, %xmm4
    vmovsd  24(%r9), %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5
    vdivsd  %xmm1, %xmm5, %xmm5
    /* Us4 = (U_K[4]*nk + ps*qs - p_K*u_K)/dk */
    vmovsd  32(%r9), %xmm6
    vmulsd  %xmm0, %xmm6, %xmm6
    vmovsd  F_PS(%rbp), %xmm7
    vmulsd  F_QS(%rbp), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  32(%r8), %xmm7
    vmulsd  8(%r8), %xmm7, %xmm7
    vsubsd  %xmm7, %xmm6, %xmm6
    vdivsd  %xmm1, %xmm6, %xmm6                /* Us4 */

    /* F = F_K + S*(Us - U_K) */
    vmovsd  F_SSTAR(%rbp), %xmm8

    vsubsd  0(%r9), %xmm2, %xmm2
    vmulsd  %xmm8, %xmm2, %xmm2
    vaddsd  0(%r10), %xmm2, %xmm2
    vmovsd  %xmm2, F_FF+0(%rbp)

    vsubsd  8(%r9), %xmm3, %xmm3
    vmulsd  %xmm8, %xmm3, %xmm3
    vaddsd  8(%r10), %xmm3, %xmm3
    vmovsd  %xmm3, F_FF+8(%rbp)

    vsubsd  16(%r9), %xmm4, %xmm4
    vmulsd  %xmm8, %xmm4, %xmm4
    vaddsd  16(%r10), %xmm4, %xmm4
    vmovsd  %xmm4, F_FF+16(%rbp)

    vsubsd  24(%r9), %xmm5, %xmm5
    vmulsd  %xmm8, %xmm5, %xmm5
    vaddsd  24(%r10), %xmm5, %xmm5
    vmovsd  %xmm5, F_FF+24(%rbp)

    vsubsd  32(%r9), %xmm6, %xmm6
    vmulsd  %xmm8, %xmm6, %xmm6
    vaddsd  32(%r10), %xmm6, %xmm6
    vmovsd  %xmm6, F_FF+32(%rbp)

    /* ================= STEP 4: artificial viscosity ================= */
.Lvisc:
    vmovsd  F_CVISC(%rbp), %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vcomisd %xmm1, %xmm0
    jp      .Lvisc_do                  /* NaN: treat as != 0 */
    jne     .Lvisc_do
    jmp     .Lstore

.Lvisc_do:
    /* A = cell f-1 = q cell (c-1) ; B = cell f = q cell c */
    movq    F_C(%rbp), %rbx
    movq    %rbx, %rax
    addq    $3, %rax
    imulq   $56, %rax, %rax
    addq    F_Q(%rbp), %rax            /* &q[cell c] = B */
    movq    %rax, %r9
    leaq    -56(%rax), %r8             /* A = cell c-1 */

    /* nu = cvisc * max(uA - uB, 0) */
    vmovsd  8(%r8), %xmm2
    vsubsd  8(%r9), %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3
    vmaxsd  %xmm3, %xmm2, %xmm2
    vmulsd  F_CVISC(%rbp), %xmm2, %xmm15       /* nu */

    /* C_A components, C_B components; F += nu*(C_A - C_B) */
    /* comp 0: rho */
    vmovsd  0(%r8), %xmm4
    vsubsd  0(%r9), %xmm4, %xmm4
    vmulsd  %xmm15, %xmm4, %xmm4
    vaddsd  F_FF+0(%rbp), %xmm4, %xmm4
    vmovsd  %xmm4, F_FF+0(%rbp)
    /* comp 1: rho*u */
    vmovsd  0(%r8), %xmm4
    vmulsd  8(%r8), %xmm4, %xmm4
    vmovsd  0(%r9), %xmm5
    vmulsd  8(%r9), %xmm5, %xmm5
    vsubsd  %xmm5, %xmm4, %xmm4
    vmulsd  %xmm15, %xmm4, %xmm4
    vaddsd  F_FF+8(%rbp), %xmm4, %xmm4
    vmovsd  %xmm4, F_FF+8(%rbp)
    /* comp 2: rho*v */
    vmovsd  0(%r8), %xmm4
    vmulsd  16(%r8), %xmm4, %xmm4
    vmovsd  0(%r9), %xmm5
    vmulsd  16(%r9), %xmm5, %xmm5
    vsubsd  %xmm5, %xmm4, %xmm4
    vmulsd  %xmm15, %xmm4, %xmm4
    vaddsd  F_FF+16(%rbp), %xmm4, %xmm4
    vmovsd  %xmm4, F_FF+16(%rbp)
    /* comp 3: rho*w */
    vmovsd  0(%r8), %xmm4
    vmulsd  24(%r8), %xmm4, %xmm4
    vmovsd  0(%r9), %xmm5
    vmulsd  24(%r9), %xmm5, %xmm5
    vsubsd  %xmm5, %xmm4, %xmm4
    vmulsd  %xmm15, %xmm4, %xmm4
    vaddsd  F_FF+24(%rbp), %xmm4, %xmm4
    vmovsd  %xmm4, F_FF+24(%rbp)
    /* comp 4: 0.5*rho*(u^2+v^2+w^2) + re */
    vmovsd  8(%r8), %xmm4
    vmulsd  %xmm4, %xmm4, %xmm4
    vmovsd  16(%r8), %xmm5
    vmulsd  %xmm5, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  24(%r8), %xmm5
    vmulsd  %xmm5, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmulsd  0(%r8), %xmm4, %xmm4
    vmulsd  .LC05(%rip), %xmm4, %xmm4
    vaddsd  48(%r8), %xmm4, %xmm4              /* C_A[4] */
    vmovsd  8(%r9), %xmm6
    vmulsd  %xmm6, %xmm6, %xmm6
    vmovsd  16(%r9), %xmm7
    vmulsd  %xmm7, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  24(%r9), %xmm7
    vmulsd  %xmm7, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  0(%r9), %xmm6, %xmm6
    vmulsd  .LC05(%rip), %xmm6, %xmm6
    vaddsd  48(%r9), %xmm6, %xmm6              /* C_B[4] */
    vsubsd  %xmm6, %xmm4, %xmm4
    vmulsd  %xmm15, %xmm4, %xmm4
    vaddsd  F_FF+32(%rbp), %xmm4, %xmm4
    vmovsd  %xmm4, F_FF+32(%rbp)

.Lstore:
    /* flux[5*c + v] = F[v] */
    movq    F_C(%rbp), %rbx
    movq    F_FLUX(%rbp), %rax
    leaq    (%rbx,%rbx,4), %rcx        /* 5*c */
    leaq    (%rax,%rcx,8), %rax        /* &flux[5*c] */
    vmovsd  F_FF+0(%rbp),  %xmm0
    vmovsd  %xmm0, 0(%rax)
    vmovsd  F_FF+8(%rbp),  %xmm0
    vmovsd  %xmm0, 8(%rax)
    vmovsd  F_FF+16(%rbp), %xmm0
    vmovsd  %xmm0, 16(%rax)
    vmovsd  F_FF+24(%rbp), %xmm0
    vmovsd  %xmm0, 24(%rax)
    vmovsd  F_FF+32(%rbp), %xmm0
    vmovsd  %xmm0, 32(%rax)

.Lno_face:
    /* cur_right -> prev_right (rolling) */
    vmovsd  F_CURR+0(%rbp),  %xmm0
    vmovsd  %xmm0, F_PREVR+0(%rbp)
    vmovsd  F_CURR+8(%rbp),  %xmm0
    vmovsd  %xmm0, F_PREVR+8(%rbp)
    vmovsd  F_CURR+16(%rbp), %xmm0
    vmovsd  %xmm0, F_PREVR+16(%rbp)
    vmovsd  F_CURR+24(%rbp), %xmm0
    vmovsd  %xmm0, F_PREVR+24(%rbp)
    vmovsd  F_CURR+32(%rbp), %xmm0
    vmovsd  %xmm0, F_PREVR+32(%rbp)
    vmovsd  F_CURR+40(%rbp), %xmm0
    vmovsd  %xmm0, F_PREVR+40(%rbp)
    vmovsd  F_CURR+48(%rbp), %xmm0
    vmovsd  %xmm0, F_PREVR+48(%rbp)

    movq    F_C(%rbp), %rbx
    incq    %rbx
    cmpq    F_N(%rbp), %rbx
    jle     .Lcell_loop

    addq    $FRAMESZ, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size ni_faceflux, .-ni_faceflux

    .section .rodata
    .p2align 4
.LCabsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .p2align 3
.LC1:      .double 1.0
.LC2:      .double 2.0
.LC3:      .double 3.0
.LC4:      .double 4.0
.LC5:      .double 5.0
.LC6:      .double 6.0
.LC7:      .double 7.0
.LC11:     .double 11.0
.LC05:     .double 0.5
.LC025:    .double 0.25
.LC01:     .double 0.1
.LC03:     .double 0.3
.LC06:     .double 0.6
.LC075:    .double 0.75
.LC085:    .double 0.85
.LC010:    .double 0.10
.LC050:    .double 0.50
.LC13d12:  .double 1.0833333333333333
.LC1em99:  .double 1e-99
.LC1em36:  .double 1e-36
    .section .note.GNU-stack,"",@progbits
