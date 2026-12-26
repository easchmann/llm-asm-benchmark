/* ni_faceflux: WENO5 reconstruction + HLLC/HLL Riemann solver + artificial viscosity
 *
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                  double tiny, double smalldens, double smallpres, double cvisc,
 *                  double *flux)
 *
 * Integer args: rdi=n, rsi=q, rdx=shock, rcx=hybrid; 9th arg flux on stack.
 * Double args : xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc
 *
 * Rolling sweep over cells c = -1 .. n.  Each iteration computes the
 * flattening coefficient and the WENO5 left/right interface states of cell c.
 * The right state of cell c-1 (kept in PREVR) together with the left state of
 * cell c form the Riemann problem at face c, so one flux is emitted per
 * iteration for c = 0 .. n.
 *
 * All scratch is addressed off %rbx (set to %rsp after the frame is carved
 * out), so it can never collide with the saved callee-saved registers that
 * live just below the incoming %rbp.
 */

/* scratch slot offsets relative to %rbx (frame base, all positive) */
#define S_N          0
#define S_Q          8
#define S_SHOCK     16
#define S_HYBRID    24
#define S_FLUX      32
#define S_TINY      40
#define S_SDENS     48
#define S_SPRES     56
#define S_CVISC     64
#define S_C         72
#define S_FLAT      80
#define S_PREVR     96      /* 7 doubles */
#define S_CURL     160      /* 7 doubles */
#define S_CURR     224      /* 7 doubles */
#define S_UL       288      /* 5 doubles */
#define S_UR       352
#define S_FL       416
#define S_FR       480
#define S_F        544
#define S_MISC     608      /* 8 doubles */

    .text
    .globl ni_faceflux
    .type  ni_faceflux, @function
ni_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $768, %rsp
    andq    $-32, %rsp
    movq    %rsp, %rbx                  /* rbx = frame base for scratch */

    /* ---- stash arguments ---- */
    movq    %rdi, S_N(%rbx)
    movq    %rsi, S_Q(%rbx)
    movq    %rdx, S_SHOCK(%rbx)
    movq    %rcx, S_HYBRID(%rbx)
    movq    16(%rbp), %rax              /* 9th arg: flux */
    movq    %rax, S_FLUX(%rbx)
    vmovsd  %xmm0, S_TINY(%rbx)
    vmovsd  %xmm1, S_SDENS(%rbx)
    vmovsd  %xmm2, S_SPRES(%rbx)
    vmovsd  %xmm3, S_CVISC(%rbx)

    movq    $-1, %rax
    movq    %rax, S_C(%rbx)

/* =================================================================== */
.Lcell_loop:
    movq    S_C(%rbx), %rcx             /* rcx = c */

    /* base of cell c: q + 56*c + 168 */
    movq    S_Q(%rbx), %rsi
    imulq   $56, %rcx, %rax
    addq    $168, %rax
    addq    %rax, %rsi
    movq    %rsi, %r12                  /* r12 = &q[cell c][0] */

/* ------------------------- step 1: flattening ---------------------- */
    vmovsd  88(%rsi), %xmm0             /* p[c+1] = 32 + 56 */
    vsubsd  -24(%rsi), %xmm0, %xmm0     /* p[c-1] = 32 - 56 */
    vandpd  .LCabsmask(%rip), %xmm0, %xmm4      /* d1 */
    vmovsd  144(%rsi), %xmm0            /* p[c+2] = 32 + 112 */
    vsubsd  -80(%rsi), %xmm0, %xmm0     /* p[c-2] = 32 - 112 */
    vandpd  .LCabsmask(%rip), %xmm0, %xmm5      /* d2 */

    vmaxsd  .LC1em99(%rip), %xmm5, %xmm5
    vdivsd  %xmm5, %xmm4, %xmm6         /* b */

    vmovsd  40(%rsi), %xmm7             /* gamma[c] */
    vmulsd  32(%rsi), %xmm7, %xmm7      /* gamma*p */
    vdivsd  %xmm7, %xmm4, %xmm7         /* z */

    /* a = max(0, min(1, (0.85 - b)/0.10)) */
    vmovsd  .LC085(%rip), %xmm8
    vsubsd  %xmm6, %xmm8, %xmm8
    vdivsd  .LC010(%rip), %xmm8, %xmm8
    vminsd  .LC1(%rip), %xmm8, %xmm8
    vxorpd  %xmm9, %xmm9, %xmm9
    vmaxsd  %xmm9, %xmm8, %xmm8         /* a */

    /* g = 1 ; if u[c+1] < u[c]: g = max(a, min(1,(0.75 - z)/0.50)) */
    vmovsd  .LC1(%rip), %xmm10
    vmovsd  64(%rsi), %xmm11            /* u[c+1] = 8 + 56 */
    vmovsd  8(%rsi), %xmm12             /* u[c] */
    vcmpltsd %xmm12, %xmm11, %xmm13
    vmovsd  .LC075(%rip), %xmm14
    vsubsd  %xmm7, %xmm14, %xmm14
    vdivsd  .LC050(%rip), %xmm14, %xmm14
    vminsd  .LC1(%rip), %xmm14, %xmm14
    vmaxsd  %xmm8, %xmm14, %xmm14
    vblendvpd %xmm13, %xmm14, %xmm10, %xmm10
    vminsd  .LC1(%rip), %xmm10, %xmm10
    vmovsd  %xmm10, S_FLAT(%rbx)

/* ------------------------ step 2: WENO5 states --------------------- */
    xorq    %r13, %r13                  /* k = 0..6 */
.Lvar_loop:
    leaq    (%r12,%r13,8), %r14

    vmovsd  -112(%r14), %xmm0           /* s0 */
    vmovsd  -56(%r14),  %xmm1           /* s1 */
    vmovsd  0(%r14),    %xmm2           /* s2 */
    vmovsd  56(%r14),   %xmm3           /* s3 */
    vmovsd  112(%r14),  %xmm4           /* s4 */

    /* R1 = (2*s0 - 7*s1 + 11*s2)/6 */
    vmulsd  .LC2(%rip), %xmm0, %xmm5
    vmovsd  .LC7(%rip), %xmm11
    vmulsd  %xmm1, %xmm11, %xmm11
    vsubsd  %xmm11, %xmm5, %xmm5
    vmovsd  .LC11(%rip), %xmm11
    vmulsd  %xmm2, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm5, %xmm5
    vdivsd  .LC6(%rip), %xmm5, %xmm5

    /* R2 = (-s1 + 5*s2 + 2*s3)/6 */
    vmovsd  .LC5(%rip), %xmm11
    vmulsd  %xmm2, %xmm11, %xmm6
    vsubsd  %xmm1, %xmm6, %xmm6
    vmovsd  .LC2(%rip), %xmm11
    vmulsd  %xmm3, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm6, %xmm6
    vdivsd  .LC6(%rip), %xmm6, %xmm6

    /* R3 = (2*s2 + 5*s3 - s4)/6 */
    vmulsd  .LC2(%rip), %xmm2, %xmm7
    vmovsd  .LC5(%rip), %xmm11
    vmulsd  %xmm3, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm7, %xmm7
    vsubsd  %xmm4, %xmm7, %xmm7
    vdivsd  .LC6(%rip), %xmm7, %xmm7

    /* L1 = (-s0 + 5*s1 + 2*s2)/6 */
    vmovsd  .LC5(%rip), %xmm11
    vmulsd  %xmm1, %xmm11, %xmm8
    vsubsd  %xmm0, %xmm8, %xmm8
    vmovsd  .LC2(%rip), %xmm11
    vmulsd  %xmm2, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm8, %xmm8
    vdivsd  .LC6(%rip), %xmm8, %xmm8

    /* L2 = (2*s1 + 5*s2 - s3)/6 */
    vmovsd  .LC2(%rip), %xmm11
    vmulsd  %xmm1, %xmm11, %xmm9
    vmovsd  .LC5(%rip), %xmm11
    vmulsd  %xmm2, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm9, %xmm9
    vsubsd  %xmm3, %xmm9, %xmm9
    vdivsd  .LC6(%rip), %xmm9, %xmm9

    /* L3 = (11*s2 - 7*s3 + 2*s4)/6 */
    vmovsd  .LC11(%rip), %xmm11
    vmulsd  %xmm2, %xmm11, %xmm10
    vmovsd  .LC7(%rip), %xmm11
    vmulsd  %xmm3, %xmm11, %xmm11
    vsubsd  %xmm11, %xmm10, %xmm10
    vmovsd  .LC2(%rip), %xmm11
    vmulsd  %xmm4, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vdivsd  .LC6(%rip), %xmm10, %xmm10

    vmovsd  %xmm5,  S_MISC+0(%rbx)      /* R1 */
    vmovsd  %xmm6,  S_MISC+8(%rbx)      /* R2 */
    vmovsd  %xmm7,  S_MISC+16(%rbx)     /* R3 */
    vmovsd  %xmm8,  S_MISC+24(%rbx)     /* L1 */
    vmovsd  %xmm9,  S_MISC+32(%rbx)     /* L2 */
    vmovsd  %xmm10, S_MISC+40(%rbx)     /* L3 */

    /* --- smoothness indicators --- */
    vmovsd  .LC13o12(%rip), %xmm15

    /* b1 = 13/12*(s0-2*s1+s2)^2 + 0.25*(s0-4*s1+3*s2)^2 */
    vmovapd %xmm0, %xmm5
    vmovsd  .LC2(%rip), %xmm11
    vmulsd  %xmm1, %xmm11, %xmm11
    vsubsd  %xmm11, %xmm5, %xmm5
    vaddsd  %xmm2, %xmm5, %xmm5
    vmulsd  %xmm5, %xmm5, %xmm5
    vmulsd  %xmm15, %xmm5, %xmm5
    vmovapd %xmm0, %xmm6
    vmovsd  .LC4(%rip), %xmm11
    vmulsd  %xmm1, %xmm11, %xmm11
    vsubsd  %xmm11, %xmm6, %xmm6
    vmovsd  .LC3(%rip), %xmm11
    vmulsd  %xmm2, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm6, %xmm6
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .LC025(%rip), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5         /* b1 */

    /* b2 = 13/12*(s1-2*s2+s3)^2 + 0.25*(s1-s3)^2 */
    vmovapd %xmm1, %xmm6
    vmovsd  .LC2(%rip), %xmm11
    vmulsd  %xmm2, %xmm11, %xmm11
    vsubsd  %xmm11, %xmm6, %xmm6
    vaddsd  %xmm3, %xmm6, %xmm6
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  %xmm15, %xmm6, %xmm6
    vsubsd  %xmm3, %xmm1, %xmm11
    vmulsd  %xmm11, %xmm11, %xmm11
    vmulsd  .LC025(%rip), %xmm11, %xmm11
    vaddsd  %xmm11, %xmm6, %xmm6        /* b2 */

    /* b3 = 13/12*(s2-2*s3+s4)^2 + 0.25*(3*s2-4*s3+s4)^2 */
    vmovapd %xmm2, %xmm7
    vmovsd  .LC2(%rip), %xmm11
    vmulsd  %xmm3, %xmm11, %xmm11
    vsubsd  %xmm11, %xmm7, %xmm7
    vaddsd  %xmm4, %xmm7, %xmm7
    vmulsd  %xmm7, %xmm7, %xmm7
    vmulsd  %xmm15, %xmm7, %xmm7
    vmovsd  .LC3(%rip), %xmm11
    vmulsd  %xmm2, %xmm11, %xmm8
    vmovsd  .LC4(%rip), %xmm11
    vmulsd  %xmm3, %xmm11, %xmm11
    vsubsd  %xmm11, %xmm8, %xmm8
    vaddsd  %xmm4, %xmm8, %xmm8
    vmulsd  %xmm8, %xmm8, %xmm8
    vmulsd  .LC025(%rip), %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7         /* b3 */

    /* tau = |b1 - b3| ; ck = 1 + tau/(bk + 1e-36) */
    vsubsd  %xmm7, %xmm5, %xmm11
    vandpd  .LCabsmask(%rip), %xmm11, %xmm11
    vmovsd  .LC1em36(%rip), %xmm12
    vmovsd  .LC1(%rip), %xmm13

    vaddsd  %xmm12, %xmm5, %xmm5
    vdivsd  %xmm5, %xmm11, %xmm5
    vaddsd  %xmm13, %xmm5, %xmm5        /* c1 */
    vaddsd  %xmm12, %xmm6, %xmm6
    vdivsd  %xmm6, %xmm11, %xmm6
    vaddsd  %xmm13, %xmm6, %xmm6        /* c2 */
    vaddsd  %xmm12, %xmm7, %xmm7
    vdivsd  %xmm7, %xmm11, %xmm7
    vaddsd  %xmm13, %xmm7, %xmm7        /* c3 */

    /* right: (0.1,0.6,0.3) */
    vmulsd  .LC01(%rip), %xmm5, %xmm8
    vmulsd  .LC06(%rip), %xmm6, %xmm9
    vmulsd  .LC03(%rip), %xmm7, %xmm10
    vaddsd  %xmm9, %xmm8, %xmm14
    vaddsd  %xmm10, %xmm14, %xmm14
    vdivsd  %xmm14, %xmm8, %xmm8
    vdivsd  %xmm14, %xmm9, %xmm9
    vdivsd  %xmm14, %xmm10, %xmm10
    vmulsd  S_MISC+0(%rbx), %xmm8, %xmm8
    vmulsd  S_MISC+8(%rbx), %xmm9, %xmm9
    vmulsd  S_MISC+16(%rbx), %xmm10, %xmm10
    vaddsd  %xmm9, %xmm8, %xmm8
    vaddsd  %xmm10, %xmm8, %xmm8        /* r */

    /* left: (0.3,0.6,0.1) */
    vmulsd  .LC03(%rip), %xmm5, %xmm9
    vmulsd  .LC06(%rip), %xmm6, %xmm10
    vmulsd  .LC01(%rip), %xmm7, %xmm11
    vaddsd  %xmm10, %xmm9, %xmm14
    vaddsd  %xmm11, %xmm14, %xmm14
    vdivsd  %xmm14, %xmm9, %xmm9
    vdivsd  %xmm14, %xmm10, %xmm10
    vdivsd  %xmm14, %xmm11, %xmm11
    vmulsd  S_MISC+24(%rbx), %xmm9, %xmm9
    vmulsd  S_MISC+32(%rbx), %xmm10, %xmm10
    vmulsd  S_MISC+40(%rbx), %xmm11, %xmm11
    vaddsd  %xmm10, %xmm9, %xmm9
    vaddsd  %xmm11, %xmm9, %xmm9        /* l */

    /* flattening blend */
    vmovsd  S_FLAT(%rbx), %xmm12
    vmovsd  .LC1(%rip), %xmm13
    vsubsd  %xmm12, %xmm13, %xmm13
    vmulsd  %xmm2, %xmm13, %xmm13
    vmulsd  %xmm12, %xmm8, %xmm8
    vaddsd  %xmm13, %xmm8, %xmm8        /* r */
    vmulsd  %xmm12, %xmm9, %xmm9
    vaddsd  %xmm13, %xmm9, %xmm9        /* l */

    /* if (r - s2)*(s2 - l) <= 0 -> l = r = s2 */
    vsubsd  %xmm2, %xmm8, %xmm10
    vsubsd  %xmm9, %xmm2, %xmm11
    vmulsd  %xmm11, %xmm10, %xmm10
    vxorpd  %xmm14, %xmm14, %xmm14
    vcmplesd %xmm14, %xmm10, %xmm10
    vblendvpd %xmm10, %xmm2, %xmm8, %xmm8
    vblendvpd %xmm10, %xmm2, %xmm9, %xmm9

    leaq    S_CURL(%rbx), %rax
    vmovsd  %xmm9, (%rax,%r13,8)
    leaq    S_CURR(%rbx), %rax
    vmovsd  %xmm8, (%rax,%r13,8)

    incq    %r13
    cmpq    $7, %r13
    jl      .Lvar_loop

    /* floors: rho >= smalldens, p >= smallpres */
    vmovsd  S_SDENS(%rbx), %xmm0
    vmovsd  S_SPRES(%rbx), %xmm1
    vmovsd  S_CURL+0(%rbx), %xmm2
    vmaxsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, S_CURL+0(%rbx)
    vmovsd  S_CURL+32(%rbx), %xmm2
    vmaxsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, S_CURL+32(%rbx)
    vmovsd  S_CURR+0(%rbx), %xmm2
    vmaxsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, S_CURR+0(%rbx)
    vmovsd  S_CURR+32(%rbx), %xmm2
    vmaxsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, S_CURR+32(%rbx)

/* --------------------- step 3+4: flux at face c -------------------- */
    movq    S_C(%rbx), %rcx
    testq   %rcx, %rcx
    js      .Lno_face

    /* degenerate check: min(rhoL,rhoR,pL,pR) < tiny -> zero flux */
    vmovsd  S_PREVR+0(%rbx), %xmm0
    vminsd  S_PREVR+32(%rbx), %xmm0, %xmm0
    vminsd  S_CURL+0(%rbx), %xmm0, %xmm0
    vminsd  S_CURL+32(%rbx), %xmm0, %xmm0
    vcomisd S_TINY(%rbx), %xmm0
    jb      .Lzero_flux

    /* ---- UL, FL, cL from PREVR ---- */
    leaq    S_PREVR(%rbx), %rsi
    leaq    S_UL(%rbx), %rdi
    leaq    S_FL(%rbx), %r8
    vmovsd  0(%rsi), %xmm0              /* rho */
    vmovsd  8(%rsi), %xmm1              /* u */
    vmovsd  16(%rsi), %xmm2             /* v */
    vmovsd  24(%rsi), %xmm3             /* w */
    vmovsd  32(%rsi), %xmm4             /* p */
    vmovsd  48(%rsi), %xmm5             /* re */
    vmovsd  %xmm0, 0(%rdi)
    vmulsd  %xmm1, %xmm0, %xmm6
    vmovsd  %xmm6, 8(%rdi)
    vmulsd  %xmm2, %xmm0, %xmm7
    vmovsd  %xmm7, 16(%rdi)
    vmulsd  %xmm3, %xmm0, %xmm8
    vmovsd  %xmm8, 24(%rdi)
    vmulsd  %xmm1, %xmm1, %xmm9
    vmulsd  %xmm2, %xmm2, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  %xmm3, %xmm3, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  %xmm0, %xmm9, %xmm9
    vmulsd  .LC05(%rip), %xmm9, %xmm9
    vaddsd  %xmm5, %xmm9, %xmm9         /* E */
    vmovsd  %xmm9, 32(%rdi)
    vmulsd  %xmm1, %xmm0, %xmm10
    vmovsd  %xmm10, 0(%r8)
    vmulsd  %xmm1, %xmm6, %xmm10
    vaddsd  %xmm4, %xmm10, %xmm10
    vmovsd  %xmm10, 8(%r8)
    vmulsd  %xmm1, %xmm7, %xmm10
    vmovsd  %xmm10, 16(%r8)
    vmulsd  %xmm1, %xmm8, %xmm10
    vmovsd  %xmm10, 24(%r8)
    vaddsd  %xmm4, %xmm9, %xmm10
    vmulsd  %xmm1, %xmm10, %xmm10
    vmovsd  %xmm10, 32(%r8)
    vmovsd  40(%rsi), %xmm11            /* gamma */
    vmulsd  %xmm4, %xmm11, %xmm11
    vdivsd  %xmm0, %xmm11, %xmm11
    vsqrtsd %xmm11, %xmm11, %xmm11
    vmovsd  %xmm11, S_MISC+0(%rbx)      /* cL */

    /* ---- UR, FR, cR from CURL ---- */
    leaq    S_CURL(%rbx), %rsi
    leaq    S_UR(%rbx), %rdi
    leaq    S_FR(%rbx), %r8
    vmovsd  0(%rsi), %xmm0
    vmovsd  8(%rsi), %xmm1
    vmovsd  16(%rsi), %xmm2
    vmovsd  24(%rsi), %xmm3
    vmovsd  32(%rsi), %xmm4
    vmovsd  48(%rsi), %xmm5
    vmovsd  %xmm0, 0(%rdi)
    vmulsd  %xmm1, %xmm0, %xmm6
    vmovsd  %xmm6, 8(%rdi)
    vmulsd  %xmm2, %xmm0, %xmm7
    vmovsd  %xmm7, 16(%rdi)
    vmulsd  %xmm3, %xmm0, %xmm8
    vmovsd  %xmm8, 24(%rdi)
    vmulsd  %xmm1, %xmm1, %xmm9
    vmulsd  %xmm2, %xmm2, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  %xmm3, %xmm3, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  %xmm0, %xmm9, %xmm9
    vmulsd  .LC05(%rip), %xmm9, %xmm9
    vaddsd  %xmm5, %xmm9, %xmm9
    vmovsd  %xmm9, 32(%rdi)
    vmulsd  %xmm1, %xmm0, %xmm10
    vmovsd  %xmm10, 0(%r8)
    vmulsd  %xmm1, %xmm6, %xmm10
    vaddsd  %xmm4, %xmm10, %xmm10
    vmovsd  %xmm10, 8(%r8)
    vmulsd  %xmm1, %xmm7, %xmm10
    vmovsd  %xmm10, 16(%r8)
    vmulsd  %xmm1, %xmm8, %xmm10
    vmovsd  %xmm10, 24(%r8)
    vaddsd  %xmm4, %xmm9, %xmm10
    vmulsd  %xmm1, %xmm10, %xmm10
    vmovsd  %xmm10, 32(%r8)
    vmovsd  40(%rsi), %xmm11
    vmulsd  %xmm4, %xmm11, %xmm11
    vdivsd  %xmm0, %xmm11, %xmm11
    vsqrtsd %xmm11, %xmm11, %xmm11
    vmovsd  %xmm11, S_MISC+8(%rbx)      /* cR */

    /* ---- SL, SR ---- */
    vmovsd  S_PREVR+8(%rbx), %xmm0      /* uL */
    vmovsd  S_MISC+0(%rbx), %xmm1       /* cL */
    vmovsd  S_CURL+8(%rbx), %xmm2       /* uR */
    vmovsd  S_MISC+8(%rbx), %xmm3       /* cR */
    vsubsd  %xmm1, %xmm0, %xmm4
    vsubsd  %xmm3, %xmm2, %xmm5
    vminsd  %xmm5, %xmm4, %xmm4         /* SL */
    vaddsd  %xmm1, %xmm0, %xmm6
    vaddsd  %xmm3, %xmm2, %xmm7
    vmaxsd  %xmm7, %xmm6, %xmm6         /* SR */
    vmovsd  %xmm4, S_MISC+16(%rbx)
    vmovsd  %xmm6, S_MISC+24(%rbx)

    /* hybrid HLL at shocks? */
    cmpq    $0, S_HYBRID(%rbx)
    je      .Lhllc
    movq    S_SHOCK(%rbx), %rsi
    movq    (%rsi,%rcx,8), %rax         /* shock[(c-1)+1] */
    orq     8(%rsi,%rcx,8), %rax        /* shock[c+1] */
    jz      .Lhllc

    /* ---- plain HLL ---- */
    vxorpd  %xmm0, %xmm0, %xmm0
    vcomisd %xmm0, %xmm4
    ja      .Lflux_is_FL                /* SL > 0 */
    vcomisd %xmm0, %xmm6
    jb      .Lflux_is_FR                /* SR < 0 */

    vsubsd  %xmm4, %xmm6, %xmm7         /* SR - SL */
    vmulsd  %xmm4, %xmm6, %xmm8         /* SR*SL */
    xorq    %r13, %r13
.Lhll_loop:
    leaq    S_FL(%rbx), %rax
    vmovsd  (%rax,%r13,8), %xmm9
    vmulsd  %xmm6, %xmm9, %xmm9
    leaq    S_FR(%rbx), %rax
    vmovsd  (%rax,%r13,8), %xmm10
    vmulsd  %xmm4, %xmm10, %xmm10
    vsubsd  %xmm10, %xmm9, %xmm9
    leaq    S_UR(%rbx), %rax
    vmovsd  (%rax,%r13,8), %xmm10
    leaq    S_UL(%rbx), %rax
    vsubsd  (%rax,%r13,8), %xmm10, %xmm10
    vmulsd  %xmm8, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vdivsd  %xmm7, %xmm9, %xmm9
    leaq    S_F(%rbx), %rax
    vmovsd  %xmm9, (%rax,%r13,8)
    incq    %r13
    cmpq    $5, %r13
    jl      .Lhll_loop
    jmp     .Lvisc

.Lflux_is_FL:
    xorq    %r13, %r13
.Lcpyl_loop:
    leaq    S_FL(%rbx), %rax
    vmovsd  (%rax,%r13,8), %xmm0
    leaq    S_F(%rbx), %rax
    vmovsd  %xmm0, (%rax,%r13,8)
    incq    %r13
    cmpq    $5, %r13
    jl      .Lcpyl_loop
    jmp     .Lvisc

.Lflux_is_FR:
    xorq    %r13, %r13
.Lcpyr_loop:
    leaq    S_FR(%rbx), %rax
    vmovsd  (%rax,%r13,8), %xmm0
    leaq    S_F(%rbx), %rax
    vmovsd  %xmm0, (%rax,%r13,8)
    incq    %r13
    cmpq    $5, %r13
    jl      .Lcpyr_loop
    jmp     .Lvisc

/* ------------------------------ HLLC ------------------------------- */
.Lhllc:
    vmovsd  S_MISC+16(%rbx), %xmm4      /* SL */
    vmovsd  S_MISC+24(%rbx), %xmm6      /* SR */
    vxorpd  %xmm0, %xmm0, %xmm0
    vcomisd %xmm0, %xmm4
    jae     .Lflux_is_FL                /* SL >= 0 */
    vcomisd %xmm0, %xmm6
    jb      .Lflux_is_FR                /* SR < 0 */

    vmovsd  S_PREVR+0(%rbx), %xmm8      /* rhoL */
    vmovsd  S_PREVR+8(%rbx), %xmm9      /* uL */
    vmovsd  S_CURL+0(%rbx), %xmm10      /* rhoR */
    vmovsd  S_CURL+8(%rbx), %xmm11      /* uR */
    vsubsd  %xmm9, %xmm4, %xmm12
    vmulsd  %xmm8, %xmm12, %xmm12       /* lm = rhoL*(SL-uL) */
    vsubsd  %xmm11, %xmm6, %xmm13
    vmulsd  %xmm10, %xmm13, %xmm13      /* rm = rhoR*(SR-uR) */

    vmulsd  %xmm11, %xmm13, %xmm14      /* rm*uR */
    vmulsd  %xmm9, %xmm12, %xmm15       /* lm*uL */
    vsubsd  %xmm15, %xmm14, %xmm14
    vaddsd  S_PREVR+32(%rbx), %xmm14, %xmm14
    vsubsd  S_CURL+32(%rbx), %xmm14, %xmm14
    vsubsd  %xmm12, %xmm13, %xmm15      /* rm - lm */
    vdivsd  %xmm15, %xmm14, %xmm14      /* qs */

    vsubsd  %xmm9, %xmm14, %xmm15
    vmulsd  %xmm12, %xmm15, %xmm15
    vaddsd  S_PREVR+32(%rbx), %xmm15, %xmm15    /* ps */

    vmovsd  %xmm14, S_MISC+32(%rbx)     /* qs */
    vmovsd  %xmm15, S_MISC+40(%rbx)     /* ps */

    vxorpd  %xmm0, %xmm0, %xmm0
    vcomisd %xmm0, %xmm14
    jb      .Lhllc_right
    leaq    S_PREVR(%rbx), %r14         /* primitive state K */
    leaq    S_UL(%rbx), %r15            /* U_K */
    leaq    S_FL(%rbx), %r9             /* F_K */
    vmovsd  S_MISC+16(%rbx), %xmm7      /* S = SL */
    jmp     .Lhllc_star
.Lhllc_right:
    leaq    S_CURL(%rbx), %r14
    leaq    S_UR(%rbx), %r15
    leaq    S_FR(%rbx), %r9
    vmovsd  S_MISC+24(%rbx), %xmm7      /* S = SR */

.Lhllc_star:
    vmovsd  %xmm7, S_MISC+48(%rbx)      /* S */
    vmovsd  S_MISC+32(%rbx), %xmm14     /* qs */
    vmovsd  8(%r14), %xmm1              /* u_K */
    vsubsd  %xmm1, %xmm7, %xmm2         /* nk = S - u_K */
    vsubsd  %xmm14, %xmm7, %xmm3        /* dk = S - qs */
    vdivsd  %xmm3, %xmm2, %xmm4         /* nk/dk */

    vmovsd  0(%r14), %xmm5              /* rho_K */
    vmulsd  %xmm4, %xmm5, %xmm5         /* Us0 */
    vmulsd  %xmm14, %xmm5, %xmm6        /* Us1 = Us0*qs */
    vmovsd  16(%r15), %xmm8
    vmulsd  %xmm4, %xmm8, %xmm8         /* Us2 */
    vmovsd  24(%r15), %xmm9
    vmulsd  %xmm4, %xmm9, %xmm9         /* Us3 */
    vmovsd  32(%r15), %xmm10            /* E_K */
    vmulsd  %xmm2, %xmm10, %xmm10       /* E_K*nk */
    vmovsd  S_MISC+40(%rbx), %xmm11     /* ps */
    vmulsd  %xmm14, %xmm11, %xmm11      /* ps*qs */
    vaddsd  %xmm11, %xmm10, %xmm10
    vmovsd  32(%r14), %xmm11            /* p_K */
    vmulsd  %xmm1, %xmm11, %xmm11       /* p_K*u_K */
    vsubsd  %xmm11, %xmm10, %xmm10
    vdivsd  %xmm3, %xmm10, %xmm10       /* Us4 */

    /* F = F_K + S*(Us - U_K) */
    vmovsd  S_MISC+48(%rbx), %xmm7
    leaq    S_F(%rbx), %rax

    vsubsd  0(%r15), %xmm5, %xmm5
    vmulsd  %xmm7, %xmm5, %xmm5
    vaddsd  0(%r9), %xmm5, %xmm5
    vmovsd  %xmm5, 0(%rax)

    vsubsd  8(%r15), %xmm6, %xmm6
    vmulsd  %xmm7, %xmm6, %xmm6
    vaddsd  8(%r9), %xmm6, %xmm6
    vmovsd  %xmm6, 8(%rax)

    vsubsd  16(%r15), %xmm8, %xmm8
    vmulsd  %xmm7, %xmm8, %xmm8
    vaddsd  16(%r9), %xmm8, %xmm8
    vmovsd  %xmm8, 16(%rax)

    vsubsd  24(%r15), %xmm9, %xmm9
    vmulsd  %xmm7, %xmm9, %xmm9
    vaddsd  24(%r9), %xmm9, %xmm9
    vmovsd  %xmm9, 24(%rax)

    vsubsd  32(%r15), %xmm10, %xmm10
    vmulsd  %xmm7, %xmm10, %xmm10
    vaddsd  32(%r9), %xmm10, %xmm10
    vmovsd  %xmm10, 32(%rax)
    jmp     .Lvisc

.Lzero_flux:
    vxorpd  %xmm0, %xmm0, %xmm0
    leaq    S_F(%rbx), %rax
    vmovsd  %xmm0, 0(%rax)
    vmovsd  %xmm0, 8(%rax)
    vmovsd  %xmm0, 16(%rax)
    vmovsd  %xmm0, 24(%rax)
    vmovsd  %xmm0, 32(%rax)

/* ------------------- step 4: artificial viscosity ------------------ */
.Lvisc:
    vmovsd  S_CVISC(%rbx), %xmm15
    vxorpd  %xmm0, %xmm0, %xmm0
    vucomisd %xmm0, %xmm15
    jp      .Lvisc_do
    je      .Lstore_flux
.Lvisc_do:
    movq    S_C(%rbx), %rcx
    movq    S_Q(%rbx), %rsi
    imulq   $56, %rcx, %rax
    addq    $168, %rax
    addq    %rax, %rsi                  /* B = cell c */
    leaq    -56(%rsi), %rdi             /* A = cell c-1 */

    vmovsd  8(%rdi), %xmm1
    vsubsd  8(%rsi), %xmm1, %xmm1       /* uA - uB */
    vxorpd  %xmm0, %xmm0, %xmm0
    vmaxsd  %xmm0, %xmm1, %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1        /* nu */

    vmovsd  0(%rdi), %xmm2              /* rhoA */
    vmovsd  8(%rdi), %xmm3
    vmovsd  16(%rdi), %xmm4
    vmovsd  24(%rdi), %xmm5
    vmovsd  48(%rdi), %xmm6
    vmulsd  %xmm3, %xmm2, %xmm7         /* rho*u */
    vmulsd  %xmm4, %xmm2, %xmm8
    vmulsd  %xmm5, %xmm2, %xmm9
    vmulsd  %xmm3, %xmm3, %xmm10
    vmulsd  %xmm4, %xmm4, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vmulsd  %xmm5, %xmm5, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vmulsd  %xmm2, %xmm10, %xmm10
    vmulsd  .LC05(%rip), %xmm10, %xmm10
    vaddsd  %xmm6, %xmm10, %xmm10       /* CA4 */

    vmovsd  0(%rsi), %xmm12             /* rhoB */
    vsubsd  %xmm12, %xmm2, %xmm2        /* CA0 - CB0 */
    vmovsd  8(%rsi), %xmm13
    vmovsd  16(%rsi), %xmm14
    vmulsd  %xmm13, %xmm12, %xmm0
    vsubsd  %xmm0, %xmm7, %xmm7
    vmulsd  %xmm14, %xmm12, %xmm0
    vsubsd  %xmm0, %xmm8, %xmm8
    vmovsd  24(%rsi), %xmm15
    vmulsd  %xmm15, %xmm12, %xmm0
    vsubsd  %xmm0, %xmm9, %xmm9
    vmulsd  %xmm13, %xmm13, %xmm0
    vmulsd  %xmm14, %xmm14, %xmm11
    vaddsd  %xmm11, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm15, %xmm11
    vaddsd  %xmm11, %xmm0, %xmm0
    vmulsd  %xmm12, %xmm0, %xmm0
    vmulsd  .LC05(%rip), %xmm0, %xmm0
    vaddsd  48(%rsi), %xmm0, %xmm0      /* CB4 */
    vsubsd  %xmm0, %xmm10, %xmm10

    leaq    S_F(%rbx), %rax
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  0(%rax), %xmm2, %xmm2
    vmovsd  %xmm2, 0(%rax)
    vmulsd  %xmm1, %xmm7, %xmm7
    vaddsd  8(%rax), %xmm7, %xmm7
    vmovsd  %xmm7, 8(%rax)
    vmulsd  %xmm1, %xmm8, %xmm8
    vaddsd  16(%rax), %xmm8, %xmm8
    vmovsd  %xmm8, 16(%rax)
    vmulsd  %xmm1, %xmm9, %xmm9
    vaddsd  24(%rax), %xmm9, %xmm9
    vmovsd  %xmm9, 24(%rax)
    vmulsd  %xmm1, %xmm10, %xmm10
    vaddsd  32(%rax), %xmm10, %xmm10
    vmovsd  %xmm10, 32(%rax)

.Lstore_flux:
    movq    S_C(%rbx), %rcx
    movq    S_FLUX(%rbx), %rdi
    imulq   $40, %rcx, %rax
    addq    %rax, %rdi
    leaq    S_F(%rbx), %rsi
    vmovsd  0(%rsi), %xmm0
    vmovsd  %xmm0, 0(%rdi)
    vmovsd  8(%rsi), %xmm0
    vmovsd  %xmm0, 8(%rdi)
    vmovsd  16(%rsi), %xmm0
    vmovsd  %xmm0, 16(%rdi)
    vmovsd  24(%rsi), %xmm0
    vmovsd  %xmm0, 24(%rdi)
    vmovsd  32(%rsi), %xmm0
    vmovsd  %xmm0, 32(%rdi)

.Lno_face:
    /* PREVR <- CURR */
    xorq    %r13, %r13
.Lshift_loop:
    leaq    S_CURR(%rbx), %rax
    vmovsd  (%rax,%r13,8), %xmm0
    leaq    S_PREVR(%rbx), %rax
    vmovsd  %xmm0, (%rax,%r13,8)
    incq    %r13
    cmpq    $7, %r13
    jl      .Lshift_loop

    movq    S_C(%rbx), %rcx
    incq    %rcx
    movq    %rcx, S_C(%rbx)
    cmpq    S_N(%rbx), %rcx
    jle     .Lcell_loop

    leaq    -40(%rbp), %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size ni_faceflux, .-ni_faceflux

/* ---------------------------- constants ---------------------------- */
    .section .rodata
    .align 16
.LCabsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
.LC1:       .double 1.0
.LC2:       .double 2.0
.LC3:       .double 3.0
.LC4:       .double 4.0
.LC5:       .double 5.0
.LC6:       .double 6.0
.LC7:       .double 7.0
.LC11:      .double 11.0
.LC05:      .double 0.5
.LC025:     .double 0.25
.LC010:     .double 0.10
.LC050:     .double 0.50
.LC075:     .double 0.75
.LC085:     .double 0.85
.LC01:      .double 0.1
.LC03:      .double 0.3
.LC06:      .double 0.6
.LC13o12:   .double 1.0833333333333333333333
.LC1em99:   .double 1e-99
.LC1em36:   .double 1e-36

    .section .note.GNU-stack,"",@progbits
