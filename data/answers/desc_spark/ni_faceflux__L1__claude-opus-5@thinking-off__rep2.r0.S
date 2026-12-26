/* ni_faceflux : WENO5 reconstruction + HLL/HLLC Riemann solver + artificial viscosity
 *
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                  double tiny, double smalldens, double smallpres, double cvisc,
 *                  double *flux)
 *
 *   rdi = n, rsi = q, rdx = shock, rcx = hybrid, r8 = flux
 *   xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
 *
 * q holds cells -3 .. n+2, 7 doubles each; cell i is at q + 56*(i+3).
 * Offsets inside a cell: 0 rho, 8 u, 16 v, 24 w, 32 p, 40 gamma, 48 re.
 *
 * The cells c = -1 .. n are visited in order.  Each cell is reconstructed
 * exactly once (flattening + WENO5 for the 7 variables), producing left[c]
 * and right[c].  right[c-1] is carried over from the previous iteration, so
 * for c >= 0 the face f = c has L = right[c-1] and R = left[c] and its flux
 * is emitted immediately.  No scratch array proportional to n is needed.
 */

    .text
    .globl  ni_faceflux
    .type   ni_faceflux, @function

/* ------- stack frame, all offsets from %rbp and below the pushed GPRs -------
 * -8 .. -48 hold the pushed rbx,r12,r13,r14,r15 (and -8 is unused padding),
 * so every scratch slot starts at -64.
 */
#define F_TINY      -64
#define F_SMALLD    -72
#define F_SMALLP    -80
#define F_CVISC     -88
#define F_N         -96
#define F_Q        -104
#define F_SHOCK    -112
#define F_FLUX     -120
#define F_HYBRID   -128
#define F_FLAT     -136
#define F_T1       -144
#define F_T2       -152
#define F_UL       -160
#define F_UR       -168
#define F_SL       -176
#define F_SR       -184
/* 7-double face states */
#define F_L0       -256          /* left[c]        : -256 .. -200 */
#define F_R0       -320          /* right[c]       : -320 .. -264 */
#define F_PREV     -384          /* right[c-1]     : -384 .. -328 */
/* 5-double vectors */
#define F_UVL      -448
#define F_FVL      -512
#define F_UVR      -576
#define F_FVR      -640
#define F_OUT      -704
#define FRAMESZ     768

ni_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $FRAMESZ, %rsp

    movq    %rdi, F_N(%rbp)
    movq    %rsi, F_Q(%rbp)
    movq    %rdx, F_SHOCK(%rbp)
    movq    %rcx, F_HYBRID(%rbp)
    movq    %r8,  F_FLUX(%rbp)
    vmovsd  %xmm0, F_TINY(%rbp)
    vmovsd  %xmm1, F_SMALLD(%rbp)
    vmovsd  %xmm2, F_SMALLP(%rbp)
    vmovsd  %xmm3, F_CVISC(%rbp)

    movq    $-1, %r12                   /* current cell index c */

/* =====================================================================
 *  main loop over cells c = -1 .. n
 * ===================================================================== */
.Lcell_loop:
    movq    %r12, %rax
    addq    $3, %rax
    imulq   $56, %rax, %rax
    addq    F_Q(%rbp), %rax
    movq    %rax, %r13                  /* r13 = &q[c] */

/* ---------------------------------------------------------------------
 *  step 1 : flattening coefficient flat[c]
 * --------------------------------------------------------------------- */
    vmovsd  88(%r13), %xmm0             /* p[c+1] : 32 + 56 */
    vsubsd  -24(%r13), %xmm0, %xmm0     /* p[c-1] : 32 - 56 */
    vandpd  .LCabs(%rip), %xmm0, %xmm0  /* d1 */
    vmovsd  144(%r13), %xmm1            /* p[c+2] : 32 + 112 */
    vsubsd  -80(%r13), %xmm1, %xmm1     /* p[c-2] : 32 - 112 */
    vandpd  .LCabs(%rip), %xmm1, %xmm1  /* d2 */
    vmaxsd  .LCden(%rip), %xmm1, %xmm1  /* max(d2, 1e-99) */
    vdivsd  %xmm1, %xmm0, %xmm2         /* b = d1/max(d2,1e-99) */

    vmovsd  32(%r13), %xmm3             /* p[c] */
    vmulsd  40(%r13), %xmm3, %xmm3      /* gamma[c]*p[c] */
    vdivsd  %xmm3, %xmm0, %xmm3         /* z */

    /* a = max(0, min(1, (0.85 - b)/0.10)) */
    vmovsd  .LC085(%rip), %xmm4
    vsubsd  %xmm2, %xmm4, %xmm4
    vdivsd  .LC010(%rip), %xmm4, %xmm4
    vminsd  .LC1(%rip), %xmm4, %xmm4
    vxorpd  %xmm5, %xmm5, %xmm5
    vmaxsd  %xmm5, %xmm4, %xmm4         /* a */

    /* candidate = max(a, min(1, (0.75 - z)/0.50)) */
    vmovsd  .LC075(%rip), %xmm6
    vsubsd  %xmm3, %xmm6, %xmm6
    vdivsd  .LC050(%rip), %xmm6, %xmm6
    vminsd  .LC1(%rip), %xmm6, %xmm6
    vmaxsd  %xmm4, %xmm6, %xmm6

    /* g = 1, replaced by candidate when u[c+1] < u[c] */
    vmovsd  .LC1(%rip), %xmm7
    vmovsd  64(%r13), %xmm8             /* u[c+1] : 8 + 56 */
    vcmpltsd 8(%r13), %xmm8, %xmm8
    vblendvpd %xmm8, %xmm6, %xmm7, %xmm0
    vminsd  .LC1(%rip), %xmm0, %xmm0    /* flat = min(1, g) */
    vmovsd  %xmm0, F_FLAT(%rbp)

/* ---------------------------------------------------------------------
 *  step 2 : WENO5 reconstruction, variables k = 0 .. 6
 * --------------------------------------------------------------------- */
    xorl    %ebx, %ebx
.Lvar_loop:
    leaq    (%r13,%rbx,8), %r14         /* &q[c][k] */
    vmovsd  -112(%r14), %xmm8           /* s0 */
    vmovsd  -56(%r14),  %xmm9           /* s1 */
    vmovsd  (%r14),     %xmm10          /* s2 */
    vmovsd  56(%r14),   %xmm11          /* s3 */
    vmovsd  112(%r14),  %xmm12          /* s4 */

    /* b1 = 13/12*(s0 - 2 s1 + s2)^2 + 1/4*(s0 - 4 s1 + 3 s2)^2 */
    vmovsd  %xmm8, %xmm0, %xmm0
    vsubsd  %xmm9, %xmm0, %xmm0
    vsubsd  %xmm9, %xmm0, %xmm0
    vaddsd  %xmm10, %xmm0, %xmm0
    vmulsd  %xmm0, %xmm0, %xmm0
    vmulsd  .LC1312(%rip), %xmm0, %xmm0
    vmovsd  %xmm8, %xmm1, %xmm1
    vmovsd  .LC4(%rip), %xmm2
    vmulsd  %xmm9, %xmm2, %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    vmovsd  .LC3(%rip), %xmm2
    vmulsd  %xmm10, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vmulsd  .LC025(%rip), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm13        /* b1 */

    /* b2 = 13/12*(s1 - 2 s2 + s3)^2 + 1/4*(s1 - s3)^2 */
    vmovsd  %xmm9, %xmm0, %xmm0
    vsubsd  %xmm10, %xmm0, %xmm0
    vsubsd  %xmm10, %xmm0, %xmm0
    vaddsd  %xmm11, %xmm0, %xmm0
    vmulsd  %xmm0, %xmm0, %xmm0
    vmulsd  .LC1312(%rip), %xmm0, %xmm0
    vmovsd  %xmm9, %xmm1, %xmm1
    vsubsd  %xmm11, %xmm1, %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vmulsd  .LC025(%rip), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm14        /* b2 */

    /* b3 = 13/12*(s2 - 2 s3 + s4)^2 + 1/4*(3 s2 - 4 s3 + s4)^2 */
    vmovsd  %xmm10, %xmm0, %xmm0
    vsubsd  %xmm11, %xmm0, %xmm0
    vsubsd  %xmm11, %xmm0, %xmm0
    vaddsd  %xmm12, %xmm0, %xmm0
    vmulsd  %xmm0, %xmm0, %xmm0
    vmulsd  .LC1312(%rip), %xmm0, %xmm0
    vmovsd  .LC3(%rip), %xmm1
    vmulsd  %xmm10, %xmm1, %xmm1
    vmovsd  .LC4(%rip), %xmm2
    vmulsd  %xmm11, %xmm2, %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm12, %xmm1, %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vmulsd  .LC025(%rip), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm15        /* b3 */

    /* tau = |b1 - b3| ; ck = 1 + tau/(bk + 1e-36) */
    vmovsd  %xmm13, %xmm0, %xmm0
    vsubsd  %xmm15, %xmm0, %xmm0
    vandpd  .LCabs(%rip), %xmm0, %xmm0  /* tau */
    vmovsd  .LCeps(%rip), %xmm1
    vmovsd  .LC1(%rip), %xmm2
    vaddsd  %xmm1, %xmm13, %xmm3
    vdivsd  %xmm3, %xmm0, %xmm3
    vaddsd  %xmm2, %xmm3, %xmm13        /* c1 */
    vaddsd  %xmm1, %xmm14, %xmm3
    vdivsd  %xmm3, %xmm0, %xmm3
    vaddsd  %xmm2, %xmm3, %xmm14        /* c2 */
    vaddsd  %xmm1, %xmm15, %xmm3
    vdivsd  %xmm3, %xmm0, %xmm3
    vaddsd  %xmm2, %xmm3, %xmm15        /* c3 */

    /* R1 = (2 s0 - 7 s1 + 11 s2)/6 */
    vmovsd  .LC2(%rip), %xmm0
    vmulsd  %xmm8, %xmm0, %xmm0
    vmovsd  .LC7(%rip), %xmm1
    vmulsd  %xmm9, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  .LC11(%rip), %xmm1
    vmulsd  %xmm10, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  .LC6(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, F_T1(%rbp)           /* R1 */

    /* R2 = (-s1 + 5 s2 + 2 s3)/6 */
    vmovsd  .LC5(%rip), %xmm1
    vmulsd  %xmm10, %xmm1, %xmm1
    vsubsd  %xmm9, %xmm1, %xmm1
    vmovsd  .LC2(%rip), %xmm2
    vmulsd  %xmm11, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vdivsd  .LC6(%rip), %xmm1, %xmm1    /* R2 */

    /* R3 = (2 s2 + 5 s3 - s4)/6 */
    vmovsd  .LC2(%rip), %xmm2
    vmulsd  %xmm10, %xmm2, %xmm2
    vmovsd  .LC5(%rip), %xmm3
    vmulsd  %xmm11, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vsubsd  %xmm12, %xmm2, %xmm2
    vdivsd  .LC6(%rip), %xmm2, %xmm2    /* R3 */

    /* right weights (0.1, 0.6, 0.3)*ck, normalised */
    vmovsd  .LC01(%rip), %xmm3
    vmulsd  %xmm13, %xmm3, %xmm3
    vmovsd  .LC06(%rip), %xmm4
    vmulsd  %xmm14, %xmm4, %xmm4
    vmovsd  .LC03(%rip), %xmm5
    vmulsd  %xmm15, %xmm5, %xmm5
    vaddsd  %xmm4, %xmm3, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  F_T1(%rbp), %xmm7
    vmulsd  %xmm3, %xmm7, %xmm7
    vmulsd  %xmm1, %xmm4, %xmm0
    vaddsd  %xmm0, %xmm7, %xmm7
    vmulsd  %xmm2, %xmm5, %xmm0
    vaddsd  %xmm0, %xmm7, %xmm7
    vdivsd  %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, F_T2(%rbp)           /* r */

    /* L1 = (-s0 + 5 s1 + 2 s2)/6 */
    vmovsd  .LC5(%rip), %xmm1
    vmulsd  %xmm9, %xmm1, %xmm1
    vsubsd  %xmm8, %xmm1, %xmm1
    vmovsd  .LC2(%rip), %xmm2
    vmulsd  %xmm10, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vdivsd  .LC6(%rip), %xmm1, %xmm1
    vmovsd  %xmm1, F_T1(%rbp)           /* L1 */

    /* L2 = (2 s1 + 5 s2 - s3)/6 */
    vmovsd  .LC2(%rip), %xmm1
    vmulsd  %xmm9, %xmm1, %xmm1
    vmovsd  .LC5(%rip), %xmm2
    vmulsd  %xmm10, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vsubsd  %xmm11, %xmm1, %xmm1
    vdivsd  .LC6(%rip), %xmm1, %xmm1    /* L2 */

    /* L3 = (11 s2 - 7 s3 + 2 s4)/6 */
    vmovsd  .LC11(%rip), %xmm2
    vmulsd  %xmm10, %xmm2, %xmm2
    vmovsd  .LC7(%rip), %xmm3
    vmulsd  %xmm11, %xmm3, %xmm3
    vsubsd  %xmm3, %xmm2, %xmm2
    vmovsd  .LC2(%rip), %xmm3
    vmulsd  %xmm12, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vdivsd  .LC6(%rip), %xmm2, %xmm2    /* L3 */

    /* left weights (0.3, 0.6, 0.1)*ck, normalised */
    vmovsd  .LC03(%rip), %xmm3
    vmulsd  %xmm13, %xmm3, %xmm3
    vmovsd  .LC06(%rip), %xmm4
    vmulsd  %xmm14, %xmm4, %xmm4
    vmovsd  .LC01(%rip), %xmm5
    vmulsd  %xmm15, %xmm5, %xmm5
    vaddsd  %xmm4, %xmm3, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  F_T1(%rbp), %xmm7
    vmulsd  %xmm3, %xmm7, %xmm7
    vmulsd  %xmm1, %xmm4, %xmm0
    vaddsd  %xmm0, %xmm7, %xmm7
    vmulsd  %xmm2, %xmm5, %xmm0
    vaddsd  %xmm0, %xmm7, %xmm7
    vdivsd  %xmm6, %xmm7, %xmm7         /* l */

    /* flattening blend : x <- flat*x + (1 - flat)*s2 */
    vmovsd  F_FLAT(%rbp), %xmm3
    vmovsd  .LC1(%rip), %xmm4
    vsubsd  %xmm3, %xmm4, %xmm4
    vmulsd  %xmm10, %xmm4, %xmm4        /* (1-flat)*s2 */
    vmulsd  %xmm3, %xmm7, %xmm7
    vaddsd  %xmm4, %xmm7, %xmm7         /* l */
    vmovsd  F_T2(%rbp), %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0         /* r */

    /* if (r - s2)*(s2 - l) <= 0 : l = r = s2 */
    vmovsd  %xmm0, %xmm1, %xmm1
    vsubsd  %xmm10, %xmm1, %xmm1
    vmovsd  %xmm10, %xmm2, %xmm2
    vsubsd  %xmm7, %xmm2, %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vcmplesd %xmm2, %xmm1, %xmm1
    vblendvpd %xmm1, %xmm10, %xmm7, %xmm7
    vblendvpd %xmm1, %xmm10, %xmm0, %xmm0

    leaq    F_L0(%rbp), %rax
    vmovsd  %xmm7, (%rax,%rbx,8)
    leaq    F_R0(%rbp), %rax
    vmovsd  %xmm0, (%rax,%rbx,8)

    incq    %rbx
    cmpq    $7, %rbx
    jb      .Lvar_loop

    /* floors: rho >= smalldens, p >= smallpres */
    vmovsd  F_SMALLD(%rbp), %xmm0
    vmovsd  F_SMALLP(%rbp), %xmm1
    vmovsd  F_L0(%rbp), %xmm2
    vmaxsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, F_L0(%rbp)
    vmovsd  F_L0+32(%rbp), %xmm2
    vmaxsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, F_L0+32(%rbp)
    vmovsd  F_R0(%rbp), %xmm2
    vmaxsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, F_R0(%rbp)
    vmovsd  F_R0+32(%rbp), %xmm2
    vmaxsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, F_R0+32(%rbp)

    /* only cells c >= 0 own a face */
    testq   %r12, %r12
    js      .Lno_face

/* ---------------------------------------------------------------------
 *  step 3 : Riemann flux for face f = c, L = PREV, R = L0
 * --------------------------------------------------------------------- */
    vmovsd  F_PREV(%rbp), %xmm0
    vminsd  F_L0(%rbp), %xmm0, %xmm0
    vminsd  F_PREV+32(%rbp), %xmm0, %xmm0
    vminsd  F_L0+32(%rbp), %xmm0, %xmm0
    vcomisd F_TINY(%rbp), %xmm0
    jb      .Lzero_flux

    /* sound speeds and signal speeds */
    vmovsd  F_PREV+40(%rbp), %xmm0
    vmulsd  F_PREV+32(%rbp), %xmm0, %xmm0
    vdivsd  F_PREV(%rbp), %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0         /* cL */
    vmovsd  F_L0+40(%rbp), %xmm1
    vmulsd  F_L0+32(%rbp), %xmm1, %xmm1
    vdivsd  F_L0(%rbp), %xmm1, %xmm1
    vsqrtsd %xmm1, %xmm1, %xmm1         /* cR */

    vmovsd  F_PREV+8(%rbp), %xmm2       /* uL */
    vmovsd  F_L0+8(%rbp), %xmm3         /* uR */
    vmovsd  %xmm2, F_UL(%rbp)
    vmovsd  %xmm3, F_UR(%rbp)

    vsubsd  %xmm0, %xmm2, %xmm4
    vsubsd  %xmm1, %xmm3, %xmm5
    vminsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, F_SL(%rbp)           /* SL */
    vaddsd  %xmm0, %xmm2, %xmm4
    vaddsd  %xmm1, %xmm3, %xmm5
    vmaxsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, F_SR(%rbp)           /* SR */

    /* U_L and F_L */
    leaq    F_PREV(%rbp), %r14
    leaq    F_UVL(%rbp), %r15
    leaq    F_FVL(%rbp), %rbx
    vmovsd  (%r14), %xmm0               /* rho */
    vmovsd  8(%r14), %xmm1              /* u */
    vmovsd  16(%r14), %xmm2             /* v */
    vmovsd  24(%r14), %xmm3             /* w */
    vmovsd  32(%r14), %xmm4             /* p */
    vmovsd  48(%r14), %xmm5             /* re */
    vmovsd  %xmm0, (%r15)
    vmulsd  %xmm0, %xmm1, %xmm6
    vmovsd  %xmm6, 8(%r15)
    vmulsd  %xmm0, %xmm2, %xmm7
    vmovsd  %xmm7, 16(%r15)
    vmulsd  %xmm0, %xmm3, %xmm8
    vmovsd  %xmm8, 24(%r15)
    vmulsd  %xmm1, %xmm1, %xmm9
    vmulsd  %xmm2, %xmm2, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  %xmm3, %xmm3, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  %xmm0, %xmm9, %xmm9
    vmulsd  .LC05(%rip), %xmm9, %xmm9
    vaddsd  %xmm5, %xmm9, %xmm9         /* U4 */
    vmovsd  %xmm9, 32(%r15)
    vmulsd  %xmm1, %xmm0, %xmm10
    vmovsd  %xmm10, (%rbx)
    vmulsd  %xmm1, %xmm6, %xmm10
    vaddsd  %xmm4, %xmm10, %xmm10
    vmovsd  %xmm10, 8(%rbx)
    vmulsd  %xmm1, %xmm7, %xmm10
    vmovsd  %xmm10, 16(%rbx)
    vmulsd  %xmm1, %xmm8, %xmm10
    vmovsd  %xmm10, 24(%rbx)
    vaddsd  %xmm4, %xmm9, %xmm10
    vmulsd  %xmm1, %xmm10, %xmm10
    vmovsd  %xmm10, 32(%rbx)

    /* U_R and F_R */
    leaq    F_L0(%rbp), %r14
    leaq    F_UVR(%rbp), %r15
    leaq    F_FVR(%rbp), %rbx
    vmovsd  (%r14), %xmm0
    vmovsd  8(%r14), %xmm1
    vmovsd  16(%r14), %xmm2
    vmovsd  24(%r14), %xmm3
    vmovsd  32(%r14), %xmm4
    vmovsd  48(%r14), %xmm5
    vmovsd  %xmm0, (%r15)
    vmulsd  %xmm0, %xmm1, %xmm6
    vmovsd  %xmm6, 8(%r15)
    vmulsd  %xmm0, %xmm2, %xmm7
    vmovsd  %xmm7, 16(%r15)
    vmulsd  %xmm0, %xmm3, %xmm8
    vmovsd  %xmm8, 24(%r15)
    vmulsd  %xmm1, %xmm1, %xmm9
    vmulsd  %xmm2, %xmm2, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  %xmm3, %xmm3, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  %xmm0, %xmm9, %xmm9
    vmulsd  .LC05(%rip), %xmm9, %xmm9
    vaddsd  %xmm5, %xmm9, %xmm9
    vmovsd  %xmm9, 32(%r15)
    vmulsd  %xmm1, %xmm0, %xmm10
    vmovsd  %xmm10, (%rbx)
    vmulsd  %xmm1, %xmm6, %xmm10
    vaddsd  %xmm4, %xmm10, %xmm10
    vmovsd  %xmm10, 8(%rbx)
    vmulsd  %xmm1, %xmm7, %xmm10
    vmovsd  %xmm10, 16(%rbx)
    vmulsd  %xmm1, %xmm8, %xmm10
    vmovsd  %xmm10, 24(%rbx)
    vaddsd  %xmm4, %xmm9, %xmm10
    vmulsd  %xmm1, %xmm10, %xmm10
    vmovsd  %xmm10, 32(%rbx)

    /* choose HLL (hybrid and a shocked neighbour) or HLLC */
    cmpq    $0, F_HYBRID(%rbp)
    je      .Lhllc
    movq    F_SHOCK(%rbp), %rax
    movq    (%rax,%r12,8), %rcx         /* shock[f]   = cell f-1 */
    orq     8(%rax,%r12,8), %rcx        /* shock[f+1] = cell f   */
    jz      .Lhllc

/* -------- HLL -------- */
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  F_SL(%rbp), %xmm0
    vcomisd %xmm1, %xmm0
    ja      .Luse_FL                    /* SL > 0 */
    vmovsd  F_SR(%rbp), %xmm0
    vcomisd %xmm1, %xmm0
    jb      .Luse_FR                    /* SR < 0 */

    vmovsd  F_SL(%rbp), %xmm1
    vmovsd  F_SR(%rbp), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm3         /* SR*SL */
    vsubsd  %xmm1, %xmm2, %xmm4         /* SR-SL */
    xorl    %eax, %eax
.Lhll_loop:
    vmovsd  F_FVL(%rbp,%rax,8), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vmovsd  F_FVR(%rbp,%rax,8), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vsubsd  %xmm6, %xmm5, %xmm5
    vmovsd  F_UVR(%rbp,%rax,8), %xmm6
    vsubsd  F_UVL(%rbp,%rax,8), %xmm6, %xmm6
    vmulsd  %xmm3, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vdivsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, F_OUT(%rbp,%rax,8)
    incq    %rax
    cmpq    $5, %rax
    jb      .Lhll_loop
    jmp     .Lvisc

.Luse_FL:
    xorl    %eax, %eax
.LcopyL:
    vmovsd  F_FVL(%rbp,%rax,8), %xmm5
    vmovsd  %xmm5, F_OUT(%rbp,%rax,8)
    incq    %rax
    cmpq    $5, %rax
    jb      .LcopyL
    jmp     .Lvisc

.Luse_FR:
    xorl    %eax, %eax
.LcopyR:
    vmovsd  F_FVR(%rbp,%rax,8), %xmm5
    vmovsd  %xmm5, F_OUT(%rbp,%rax,8)
    incq    %rax
    cmpq    $5, %rax
    jb      .LcopyR
    jmp     .Lvisc

/* -------- HLLC -------- */
.Lhllc:
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  F_SL(%rbp), %xmm0
    vcomisd %xmm1, %xmm0
    jae     .Luse_FL                    /* SL >= 0 */
    vmovsd  F_SR(%rbp), %xmm0
    vcomisd %xmm1, %xmm0
    jb      .Luse_FR                    /* SR < 0 */

    /* lm = rho_L*(SL - uL) ; rm = rho_R*(SR - uR) */
    vmovsd  F_SL(%rbp), %xmm0
    vsubsd  F_UL(%rbp), %xmm0, %xmm0
    vmulsd  F_PREV(%rbp), %xmm0, %xmm0  /* lm */
    vmovsd  F_SR(%rbp), %xmm1
    vsubsd  F_UR(%rbp), %xmm1, %xmm1
    vmulsd  F_L0(%rbp), %xmm1, %xmm1    /* rm */

    /* qs = (rm*uR - lm*uL + pL - pR)/(rm - lm) */
    vmovsd  F_UR(%rbp), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  F_UL(%rbp), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vsubsd  %xmm3, %xmm2, %xmm2
    vaddsd  F_PREV+32(%rbp), %xmm2, %xmm2
    vsubsd  F_L0+32(%rbp), %xmm2, %xmm2
    vsubsd  %xmm0, %xmm1, %xmm3
    vdivsd  %xmm3, %xmm2, %xmm2         /* qs */

    /* ps = lm*(qs - uL) + pL */
    vmovsd  %xmm2, %xmm4, %xmm4
    vsubsd  F_UL(%rbp), %xmm4, %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    vaddsd  F_PREV+32(%rbp), %xmm4, %xmm4   /* ps */

    vxorpd  %xmm5, %xmm5, %xmm5
    vcomisd %xmm5, %xmm2
    jb      .Lhllc_right                /* qs < 0 -> right side */
    leaq    F_UVL(%rbp), %r14
    leaq    F_FVL(%rbp), %r15
    vmovsd  F_SL(%rbp), %xmm6           /* S */
    vmovsd  F_UL(%rbp), %xmm7           /* u_K */
    vmovsd  F_PREV(%rbp), %xmm8         /* rho_K */
    vmovsd  F_PREV+32(%rbp), %xmm9      /* p_K */
    jmp     .Lhllc_star
.Lhllc_right:
    leaq    F_UVR(%rbp), %r14
    leaq    F_FVR(%rbp), %r15
    vmovsd  F_SR(%rbp), %xmm6
    vmovsd  F_UR(%rbp), %xmm7
    vmovsd  F_L0(%rbp), %xmm8
    vmovsd  F_L0+32(%rbp), %xmm9

.Lhllc_star:
    vsubsd  %xmm7, %xmm6, %xmm10        /* nk = S - u_K */
    vsubsd  %xmm2, %xmm6, %xmm11        /* dk = S - qs  */
    vmovsd  %xmm10, %xmm12, %xmm12
    vdivsd  %xmm11, %xmm12, %xmm12      /* nk/dk */

    /* Us0 = rho_K*nk/dk ; F0 = FK0 + S*(Us0 - UK0) */
    vmulsd  %xmm12, %xmm8, %xmm13
    vmovsd  (%r14), %xmm0
    vsubsd  %xmm0, %xmm13, %xmm0
    vmulsd  %xmm6, %xmm0, %xmm0
    vaddsd  (%r15), %xmm0, %xmm0
    vmovsd  %xmm0, F_OUT(%rbp)
    /* Us1 = Us0*qs */
    vmulsd  %xmm2, %xmm13, %xmm14
    vmovsd  8(%r14), %xmm0
    vsubsd  %xmm0, %xmm14, %xmm0
    vmulsd  %xmm6, %xmm0, %xmm0
    vaddsd  8(%r15), %xmm0, %xmm0
    vmovsd  %xmm0, F_OUT+8(%rbp)
    /* Us2 = UK2*nk/dk */
    vmovsd  16(%r14), %xmm1
    vmulsd  %xmm12, %xmm1, %xmm14
    vsubsd  %xmm1, %xmm14, %xmm0
    vmulsd  %xmm6, %xmm0, %xmm0
    vaddsd  16(%r15), %xmm0, %xmm0
    vmovsd  %xmm0, F_OUT+16(%rbp)
    /* Us3 = UK3*nk/dk */
    vmovsd  24(%r14), %xmm1
    vmulsd  %xmm12, %xmm1, %xmm14
    vsubsd  %xmm1, %xmm14, %xmm0
    vmulsd  %xmm6, %xmm0, %xmm0
    vaddsd  24(%r15), %xmm0, %xmm0
    vmovsd  %xmm0, F_OUT+24(%rbp)
    /* Us4 = (UK4*nk + ps*qs - p_K*u_K)/dk */
    vmovsd  32(%r14), %xmm1
    vmulsd  %xmm10, %xmm1, %xmm14
    vmulsd  %xmm2, %xmm4, %xmm15
    vaddsd  %xmm15, %xmm14, %xmm14
    vmulsd  %xmm7, %xmm9, %xmm15
    vsubsd  %xmm15, %xmm14, %xmm14
    vdivsd  %xmm11, %xmm14, %xmm14
    vsubsd  %xmm1, %xmm14, %xmm0
    vmulsd  %xmm6, %xmm0, %xmm0
    vaddsd  32(%r15), %xmm0, %xmm0
    vmovsd  %xmm0, F_OUT+32(%rbp)
    jmp     .Lvisc

.Lzero_flux:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, F_OUT(%rbp)
    vmovsd  %xmm0, F_OUT+8(%rbp)
    vmovsd  %xmm0, F_OUT+16(%rbp)
    vmovsd  %xmm0, F_OUT+24(%rbp)
    vmovsd  %xmm0, F_OUT+32(%rbp)

/* ---------------------------------------------------------------------
 *  step 4 : artificial viscosity
 * --------------------------------------------------------------------- */
.Lvisc:
    vmovsd  F_CVISC(%rbp), %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vucomisd %xmm1, %xmm0
    je      .Lstore

    leaq    -56(%r13), %r14             /* A = cell f-1 */
    movq    %r13, %r15                  /* B = cell f   */

    vmovsd  8(%r14), %xmm2
    vsubsd  8(%r15), %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3
    vmaxsd  %xmm3, %xmm2, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2         /* nu */

    vmovsd  (%r14), %xmm4               /* rho A */
    vmovsd  8(%r14), %xmm5
    vmovsd  16(%r14), %xmm6
    vmovsd  24(%r14), %xmm7
    vmovsd  48(%r14), %xmm8             /* re A */
    vmovsd  (%r15), %xmm9               /* rho B */
    vmovsd  8(%r15), %xmm10
    vmovsd  16(%r15), %xmm11
    vmovsd  24(%r15), %xmm12
    vmovsd  48(%r15), %xmm13            /* re B */

    vsubsd  %xmm9, %xmm4, %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vaddsd  F_OUT(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, F_OUT(%rbp)

    vmulsd  %xmm4, %xmm5, %xmm0
    vmulsd  %xmm9, %xmm10, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vaddsd  F_OUT+8(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, F_OUT+8(%rbp)

    vmulsd  %xmm4, %xmm6, %xmm0
    vmulsd  %xmm9, %xmm11, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vaddsd  F_OUT+16(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, F_OUT+16(%rbp)

    vmulsd  %xmm4, %xmm7, %xmm0
    vmulsd  %xmm9, %xmm12, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vaddsd  F_OUT+24(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, F_OUT+24(%rbp)

    vmulsd  %xmm5, %xmm5, %xmm0
    vmulsd  %xmm6, %xmm6, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm7, %xmm7, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vmulsd  .LC05(%rip), %xmm0, %xmm0
    vaddsd  %xmm8, %xmm0, %xmm0         /* C_A[4] */
    vmulsd  %xmm10, %xmm10, %xmm1
    vmulsd  %xmm11, %xmm11, %xmm14
    vaddsd  %xmm14, %xmm1, %xmm1
    vmulsd  %xmm12, %xmm12, %xmm14
    vaddsd  %xmm14, %xmm1, %xmm1
    vmulsd  %xmm9, %xmm1, %xmm1
    vmulsd  .LC05(%rip), %xmm1, %xmm1
    vaddsd  %xmm13, %xmm1, %xmm1        /* C_B[4] */
    vsubsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vaddsd  F_OUT+32(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, F_OUT+32(%rbp)

.Lstore:
    movq    F_FLUX(%rbp), %rax
    imulq   $40, %r12, %rcx
    addq    %rcx, %rax
    vmovsd  F_OUT(%rbp), %xmm0
    vmovsd  %xmm0, (%rax)
    vmovsd  F_OUT+8(%rbp), %xmm0
    vmovsd  %xmm0, 8(%rax)
    vmovsd  F_OUT+16(%rbp), %xmm0
    vmovsd  %xmm0, 16(%rax)
    vmovsd  F_OUT+24(%rbp), %xmm0
    vmovsd  %xmm0, 24(%rax)
    vmovsd  F_OUT+32(%rbp), %xmm0
    vmovsd  %xmm0, 32(%rax)

.Lno_face:
    /* carry right[c] over as the left state of the next face */
    vmovsd  F_R0(%rbp), %xmm0
    vmovsd  %xmm0, F_PREV(%rbp)
    vmovsd  F_R0+8(%rbp), %xmm0
    vmovsd  %xmm0, F_PREV+8(%rbp)
    vmovsd  F_R0+16(%rbp), %xmm0
    vmovsd  %xmm0, F_PREV+16(%rbp)
    vmovsd  F_R0+24(%rbp), %xmm0
    vmovsd  %xmm0, F_PREV+24(%rbp)
    vmovsd  F_R0+32(%rbp), %xmm0
    vmovsd  %xmm0, F_PREV+32(%rbp)
    vmovsd  F_R0+40(%rbp), %xmm0
    vmovsd  %xmm0, F_PREV+40(%rbp)
    vmovsd  F_R0+48(%rbp), %xmm0
    vmovsd  %xmm0, F_PREV+48(%rbp)

    incq    %r12
    cmpq    F_N(%rbp), %r12
    jle     .Lcell_loop

    vzeroupper
    addq    $FRAMESZ, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   ni_faceflux, .-ni_faceflux

    .section .rodata
    .align  16
.LCabs: .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
.LCden: .double 1e-99
.LCeps: .double 1e-36
.LC1:   .double 1.0
.LC2:   .double 2.0
.LC3:   .double 3.0
.LC4:   .double 4.0
.LC5:   .double 5.0
.LC6:   .double 6.0
.LC7:   .double 7.0
.LC11:  .double 11.0
.LC05:  .double 0.5
.LC025: .double 0.25
.LC01:  .double 0.1
.LC03:  .double 0.3
.LC06:  .double 0.6
.LC010: .double 0.10
.LC050: .double 0.50
.LC075: .double 0.75
.LC085: .double 0.85
.LC1312:.double 1.0833333333333333333333333333333
