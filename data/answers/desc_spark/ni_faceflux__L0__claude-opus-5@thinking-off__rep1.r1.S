/* ni_faceflux: x86-64 System V, AT&T syntax
 *
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                  double tiny, double smalldens, double smallpres,
 *                  double cvisc, double *flux)
 *
 * integer args: rdi=n, rsi=q, rdx=shock, rcx=hybrid
 * fp args: xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc
 * stack:   8(%rsp)=flux  (at entry)
 */

    .text
    .globl ni_faceflux
    .type ni_faceflux, @function

/* ---- stack frame layout (relative to %rbp, after pushq %rbp; mov %rsp,%rbp) ----
 * The callee-saved registers are NOT pushed; they are stored into the frame,
 * so that no frame slot overlaps them.
 *
 *  -8   : saved n
 * -16   : q base pointer
 * -24   : shock pointer
 * -32   : hybrid
 * -40   : flux pointer
 * -48   : tiny
 * -56   : smalldens
 * -64   : smallpres
 * -72   : cvisc
 * -80   : c (loop counter)
 * -88   : f (flattening)
 * -96   : scratch (cp1)
 * -104  : sl
 * -112  : sr
 * -120  : nu
 * -128  : (pad)
 * -136  : saved rbx
 * -144  : saved r12
 * -152  : saved r13
 * -160  : saved r14
 * -168  : saved r15
 * -176  : (pad)
 * -240  : prevp[7]  (56 bytes used)
 * -304  : qm[7]
 * -368  : qp[7]
 * -432  : ul[5]
 * -496  : ur[5]
 * -560  : fl[5]
 * -624  : fr[5]
 * -688  : us[5]
 * -752  : ua[5]
 * -816  : ub[5]
 * allocate 832 (keeps 16-byte alignment: rsp = rbp-832, rbp%16==8 after push)
 */

#define N_      -8(%rbp)
#define QB_     -16(%rbp)
#define SHK_    -24(%rbp)
#define HYB_    -32(%rbp)
#define FLX_    -40(%rbp)
#define TINY_   -48(%rbp)
#define SDEN_   -56(%rbp)
#define SPRE_   -64(%rbp)
#define CVIS_   -72(%rbp)
#define CC_     -80(%rbp)
#define FF_     -88(%rbp)
#define SCR_    -96(%rbp)
#define SL_     -104(%rbp)
#define SR_     -112(%rbp)
#define NU_     -120(%rbp)
#define SVBX_   -136(%rbp)
#define SV12_   -144(%rbp)
#define SV13_   -152(%rbp)
#define SV14_   -160(%rbp)
#define SV15_   -168(%rbp)

#define PREVP   -240
#define QMB     -304
#define QPB     -368
#define ULB     -432
#define URB     -496
#define FLB     -560
#define FRB     -624
#define USB     -688
#define UAB     -752
#define UBB     -816

ni_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $832, %rsp

    movq    %rbx, SVBX_
    movq    %r12, SV12_
    movq    %r13, SV13_
    movq    %r14, SV14_
    movq    %r15, SV15_

    movq    %rdi, N_
    movq    %rsi, QB_
    movq    %rdx, SHK_
    movq    %rcx, HYB_
    movq    16(%rbp), %rax          /* flux (stack arg) */
    movq    %rax, FLX_
    vmovsd  %xmm0, TINY_
    vmovsd  %xmm1, SDEN_
    vmovsd  %xmm2, SPRE_
    vmovsd  %xmm3, CVIS_

    movq    $-1, CC_

/* ====================== main loop over c ====================== */
.Lcloop:
    movq    CC_, %rbx               /* c */
    movq    N_, %rax
    cmpq    %rax, %rbx
    jg      .Ldone

    /* ---- base pointer for cell c: q + 56*(c+3) ---- */
    leaq    3(%rbx), %rax
    imulq   $56, %rax, %rax
    addq    QB_, %rax
    movq    %rax, %r12              /* r12 = &Q(c,0) */

/* ================= flattening(q, c) ================= */
    /* dp = |Q(c+1,PRES) - Q(c-1,PRES)| */
    vmovsd  88(%r12), %xmm0                      /* 56+32 */
    vsubsd  -24(%r12), %xmm0, %xmm0              /* -56+32 */
    vandpd  .Labsmask(%rip), %xmm0, %xmm0        /* dp */
    /* dp2 = |Q(c+2,PRES) - Q(c-2,PRES)| */
    vmovsd  144(%r12), %xmm1                     /* 112+32 */
    vsubsd  -80(%r12), %xmm1, %xmm1              /* -112+32 */
    vandpd  .Labsmask(%rip), %xmm1, %xmm1        /* dp2 */
    /* denom = dp2 > 1e-99 ? dp2 : 1e-99 */
    vmovsd  .Le99(%rip), %xmm2
    vcmpltsd %xmm1, %xmm2, %xmm3                 /* 1e-99 < dp2 ? */
    vblendvpd %xmm3, %xmm1, %xmm2, %xmm2
    vdivsd  %xmm2, %xmm0, %xmm4                  /* b */
    /* z = dp / (gamc*pres) */
    vmovsd  40(%r12), %xmm5
    vmulsd  32(%r12), %xmm5, %xmm5
    vdivsd  %xmm5, %xmm0, %xmm5                  /* z */
    /* a = (0.85 - b)/0.10, clamp [0,1] */
    vmovsd  .L085(%rip), %xmm6
    vsubsd  %xmm4, %xmm6, %xmm6
    vmulsd  .L10p0(%rip), %xmm6, %xmm6
    vminsd  .Lone(%rip), %xmm6, %xmm6
    vxorpd  %xmm7, %xmm7, %xmm7
    vmaxsd  %xmm7, %xmm6, %xmm6                  /* a */
    /* f = 1.0 */
    vmovsd  .Lone(%rip), %xmm15
    /* if (Q(c+1,VELX) < Q(c,VELX)) */
    vmovsd  64(%r12), %xmm8                      /* 56+8 */
    vucomisd 8(%r12), %xmm8
    jae     .Lflat_done
    /* fz = (0.75 - z)/0.50 ; fz = min(fz,1) ; f = max(a,fz) */
    vmovsd  .L075(%rip), %xmm9
    vsubsd  %xmm5, %xmm9, %xmm9
    vmulsd  .L2p0(%rip), %xmm9, %xmm9
    vminsd  .Lone(%rip), %xmm9, %xmm9
    vmaxsd  %xmm9, %xmm6, %xmm15
.Lflat_done:
    vminsd  .Lone(%rip), %xmm15, %xmm15
    vmovsd  %xmm15, FF_

/* ============ reconstruct(q, c, f, smalldens, smallpres, qm, qp) ============ */
    xorl    %r13d, %r13d                        /* v = 0 */
.Lrecon:
    movq    %r13, %rax
    shlq    $3, %rax
    leaq    (%r12,%rax), %r14                   /* &Q(c, v) */

    vmovsd  -112(%r14), %xmm0                   /* s0 */
    vmovsd  -56(%r14), %xmm1                    /* s1 */
    vmovsd  (%r14), %xmm2                       /* s2 */
    vmovsd  56(%r14), %xmm3                     /* s3 */
    vmovsd  112(%r14), %xmm4                    /* s4 */

    vmovsd  .Lsixth(%rip), %xmm14               /* 1/6 */

    /* cp1 = (2 s0 - 7 s1 + 11 s2)/6 */
    vmulsd  .L2p0(%rip), %xmm0, %xmm5
    vmovsd  .L7p0(%rip), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vsubsd  %xmm6, %xmm5, %xmm5
    vmovsd  .L11p0(%rip), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  %xmm14, %xmm5, %xmm5
    vmovsd  %xmm5, SCR_                         /* cp1 */

    /* cp2 = (-s1 + 5 s2 + 2 s3)/6 */
    vmovsd  .L5p0(%rip), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6
    vsubsd  %xmm1, %xmm6, %xmm6
    vmovsd  .L2p0(%rip), %xmm7
    vmulsd  %xmm3, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm14, %xmm6, %xmm6                /* cp2 */

    /* cp3 = (2 s2 + 5 s3 - s4)/6 */
    vmovsd  .L2p0(%rip), %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vmovsd  .L5p0(%rip), %xmm8
    vmulsd  %xmm3, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vsubsd  %xmm4, %xmm7, %xmm7
    vmulsd  %xmm14, %xmm7, %xmm7                /* cp3 */

    /* cm1 = (-s0 + 5 s1 + 2 s2)/6 */
    vmovsd  .L5p0(%rip), %xmm8
    vmulsd  %xmm1, %xmm8, %xmm8
    vsubsd  %xmm0, %xmm8, %xmm8
    vmovsd  .L2p0(%rip), %xmm9
    vmulsd  %xmm2, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8
    vmulsd  %xmm14, %xmm8, %xmm8                /* cm1 */

    /* cm2 = (2 s1 + 5 s2 - s3)/6 */
    vmovsd  .L2p0(%rip), %xmm9
    vmulsd  %xmm1, %xmm9, %xmm9
    vmovsd  .L5p0(%rip), %xmm10
    vmulsd  %xmm2, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vsubsd  %xmm3, %xmm9, %xmm9
    vmulsd  %xmm14, %xmm9, %xmm9                /* cm2 */

    /* cm3 = (11 s2 - 7 s3 + 2 s4)/6 */
    vmovsd  .L11p0(%rip), %xmm10
    vmulsd  %xmm2, %xmm10, %xmm10
    vmovsd  .L7p0(%rip), %xmm11
    vmulsd  %xmm3, %xmm11, %xmm11
    vsubsd  %xmm11, %xmm10, %xmm10
    vmovsd  .L2p0(%rip), %xmm11
    vmulsd  %xmm4, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vmulsd  %xmm14, %xmm10, %xmm10              /* cm3 */

    /* ---- smoothness indicators ---- */
    /* b1: t = s0 - 2 s1 + s2 ; u = s0 - 4 s1 + 3 s2 */
    vmovsd  .L2p0(%rip), %xmm11
    vmulsd  %xmm1, %xmm11, %xmm11
    vmovapd %xmm0, %xmm12
    vsubsd  %xmm11, %xmm12, %xmm12
    vaddsd  %xmm2, %xmm12, %xmm12               /* t */
    vmulsd  %xmm12, %xmm12, %xmm12
    vmovsd  .L4p0(%rip), %xmm13
    vmulsd  %xmm1, %xmm13, %xmm13
    vmovapd %xmm0, %xmm11
    vsubsd  %xmm13, %xmm11, %xmm11
    vmovsd  .L3p0(%rip), %xmm13
    vmulsd  %xmm2, %xmm13, %xmm13
    vaddsd  %xmm13, %xmm11, %xmm11              /* u */
    vmulsd  %xmm11, %xmm11, %xmm11
    vmulsd  .L1312(%rip), %xmm12, %xmm12
    vmulsd  .L025(%rip), %xmm11, %xmm11
    vaddsd  %xmm11, %xmm12, %xmm12              /* b1 */

    /* b2: t = s1 - 2 s2 + s3 ; u = s1 - s3 */
    vmovsd  .L2p0(%rip), %xmm11
    vmulsd  %xmm2, %xmm11, %xmm11
    vmovapd %xmm1, %xmm13
    vsubsd  %xmm11, %xmm13, %xmm13
    vaddsd  %xmm3, %xmm13, %xmm13               /* t */
    vmulsd  %xmm13, %xmm13, %xmm13
    vmovapd %xmm1, %xmm11
    vsubsd  %xmm3, %xmm11, %xmm11               /* u */
    vmulsd  %xmm11, %xmm11, %xmm11
    vmulsd  .L1312(%rip), %xmm13, %xmm13
    vmulsd  .L025(%rip), %xmm11, %xmm11
    vaddsd  %xmm11, %xmm13, %xmm13              /* b2 */

    /* b3: t = s2 - 2 s3 + s4 ; u = 3 s2 - 4 s3 + s4 */
    vmovsd  .L2p0(%rip), %xmm11
    vmulsd  %xmm3, %xmm11, %xmm11
    vmovapd %xmm2, %xmm0                        /* s0 dead */
    vsubsd  %xmm11, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0                 /* t */
    vmulsd  %xmm0, %xmm0, %xmm0
    vmovsd  .L3p0(%rip), %xmm11
    vmulsd  %xmm2, %xmm11, %xmm11
    vmovsd  .L4p0(%rip), %xmm1                  /* s1 dead */
    vmulsd  %xmm3, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm11, %xmm11
    vaddsd  %xmm4, %xmm11, %xmm11               /* u */
    vmulsd  %xmm11, %xmm11, %xmm11
    vmulsd  .L1312(%rip), %xmm0, %xmm0
    vmulsd  .L025(%rip), %xmm11, %xmm11
    vaddsd  %xmm11, %xmm0, %xmm0                /* b3 */

    /* tau = |b1 - b3| */
    vmovapd %xmm12, %xmm11
    vsubsd  %xmm0, %xmm11, %xmm11
    vandpd  .Labsmask(%rip), %xmm11, %xmm11     /* tau */

    /* B_k = 1 + tau/(b_k + 1e-36) */
    vmovsd  .L1em36(%rip), %xmm1
    vmovsd  .Lone(%rip), %xmm4                  /* s4 dead */

    vaddsd  %xmm1, %xmm12, %xmm12
    vdivsd  %xmm12, %xmm11, %xmm12
    vaddsd  %xmm4, %xmm12, %xmm12               /* B1 */

    vaddsd  %xmm1, %xmm13, %xmm13
    vdivsd  %xmm13, %xmm11, %xmm13
    vaddsd  %xmm4, %xmm13, %xmm13               /* B2 */

    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm0, %xmm11, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0                 /* B3 */

    /* ---- up ---- */
    vmovsd  .L01(%rip), %xmm1
    vmulsd  %xmm12, %xmm1, %xmm1                /* w1 = .1 B1 */
    vmovsd  .L06(%rip), %xmm3
    vmulsd  %xmm13, %xmm3, %xmm3                /* w2 = .6 B2 */
    vmovsd  .L03(%rip), %xmm11
    vmulsd  %xmm0, %xmm11, %xmm11               /* w3 = .3 B3 */
    vmovapd %xmm1, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vaddsd  %xmm11, %xmm4, %xmm4                /* sum */
    vdivsd  %xmm4, %xmm1, %xmm1
    vdivsd  %xmm4, %xmm3, %xmm3
    vdivsd  %xmm4, %xmm11, %xmm11
    vmovsd  SCR_, %xmm4                         /* cp1 */
    vmulsd  %xmm4, %xmm1, %xmm1
    vmulsd  %xmm6, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm7, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm1, %xmm1                /* up */

    /* ---- um ---- */
    vmovsd  .L03(%rip), %xmm3
    vmulsd  %xmm12, %xmm3, %xmm3                /* w1 = .3 B1 */
    vmovsd  .L06(%rip), %xmm11
    vmulsd  %xmm13, %xmm11, %xmm11              /* w2 = .6 B2 */
    vmovsd  .L01(%rip), %xmm12
    vmulsd  %xmm0, %xmm12, %xmm12               /* w3 = .1 B3 */
    vmovapd %xmm3, %xmm0
    vaddsd  %xmm11, %xmm0, %xmm0
    vaddsd  %xmm12, %xmm0, %xmm0                /* sum */
    vdivsd  %xmm0, %xmm3, %xmm3
    vdivsd  %xmm0, %xmm11, %xmm11
    vdivsd  %xmm0, %xmm12, %xmm12
    vmulsd  %xmm8, %xmm3, %xmm3
    vmulsd  %xmm9, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm3, %xmm3
    vmulsd  %xmm10, %xmm12, %xmm12
    vaddsd  %xmm12, %xmm3, %xmm3                /* um */

    /* flatten */
    vmovsd  FF_, %xmm13                         /* f */
    vmovsd  .Lone(%rip), %xmm0
    vsubsd  %xmm13, %xmm0, %xmm0                /* 1-f */
    vmulsd  %xmm2, %xmm0, %xmm0                 /* (1-f)*s2 */
    vmulsd  %xmm13, %xmm3, %xmm3
    vaddsd  %xmm0, %xmm3, %xmm3                 /* um */
    vmulsd  %xmm13, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1                 /* up */

    /* if ((up - s2)*(s2 - um) <= 0) um = up = s2 */
    vmovapd %xmm1, %xmm6
    vsubsd  %xmm2, %xmm6, %xmm6
    vmovapd %xmm2, %xmm7
    vsubsd  %xmm3, %xmm7, %xmm7
    vmulsd  %xmm7, %xmm6, %xmm6
    vxorpd  %xmm7, %xmm7, %xmm7
    vucomisd %xmm6, %xmm7                       /* compare 0 with prod */
    jb      .Lrec_store                         /* 0 < prod -> keep */
    vmovapd %xmm2, %xmm3
    vmovapd %xmm2, %xmm1
.Lrec_store:
    movq    %r13, %rax
    shlq    $3, %rax
    leaq    QMB(%rbp), %rcx
    vmovsd  %xmm3, (%rcx,%rax)
    leaq    QPB(%rbp), %rcx
    vmovsd  %xmm1, (%rcx,%rax)

    incq    %r13
    cmpq    $7, %r13
    jl      .Lrecon

    /* floors */
    vmovsd  SDEN_, %xmm0
    vmovsd  SPRE_, %xmm1
    vmovsd  QMB+0(%rbp), %xmm2
    vmaxsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, QMB+0(%rbp)
    vmovsd  QMB+32(%rbp), %xmm2
    vmaxsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, QMB+32(%rbp)
    vmovsd  QPB+0(%rbp), %xmm2
    vmaxsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, QPB+0(%rbp)
    vmovsd  QPB+32(%rbp), %xmm2
    vmaxsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, QPB+32(%rbp)

/* ================= if (c >= 0) Riemann solve ================= */
    movq    CC_, %rbx
    testq   %rbx, %rbx
    js      .Lshift

    /* F = flux + 5*c */
    movq    %rbx, %rax
    imulq   $40, %rax, %rax
    addq    FLX_, %rax
    movq    %rax, %r15                          /* r15 = F */

    /* hll = hybrid && (shock[c] || shock[c+1]) */
    xorl    %r13d, %r13d
    movq    HYB_, %rax
    testq   %rax, %rax
    je      .Lhll_set
    movq    SHK_, %rax
    movq    (%rax,%rbx,8), %rcx                 /* shock[(c-1)+1] = shock[c] */
    testq   %rcx, %rcx
    jne     .Lhll_one
    movq    8(%rax,%rbx,8), %rcx                /* shock[c+1] */
    testq   %rcx, %rcx
    je      .Lhll_set
.Lhll_one:
    movl    $1, %r13d
.Lhll_set:

    /* L = prevp, R = qm */
    leaq    PREVP(%rbp), %r8                    /* L */
    leaq    QMB(%rbp), %r9                      /* R */

    /* m = min(L.dens, R.dens, L.pres, R.pres) */
    vmovsd  0(%r8), %xmm0
    vminsd  0(%r9), %xmm0, %xmm0
    vminsd  32(%r8), %xmm0, %xmm0
    vminsd  32(%r9), %xmm0, %xmm0
    vmovsd  TINY_, %xmm1
    vucomisd %xmm1, %xmm0
    jae     .Lrm_ok
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, 0(%r15)
    vmovsd  %xmm0, 8(%r15)
    vmovsd  %xmm0, 16(%r15)
    vmovsd  %xmm0, 24(%r15)
    vmovsd  %xmm0, 32(%r15)
    jmp     .Lvisc
.Lrm_ok:

    /* al, ar */
    vmovsd  40(%r8), %xmm0
    vmulsd  32(%r8), %xmm0, %xmm0
    vdivsd  0(%r8), %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0                 /* al */
    vmovsd  40(%r9), %xmm1
    vmulsd  32(%r9), %xmm1, %xmm1
    vdivsd  0(%r9), %xmm1, %xmm1
    vsqrtsd %xmm1, %xmm1, %xmm1                 /* ar */

    /* sl, sr */
    vmovsd  8(%r8), %xmm2
    vmovsd  8(%r9), %xmm3
    vsubsd  %xmm0, %xmm2, %xmm4
    vsubsd  %xmm1, %xmm3, %xmm5
    vminsd  %xmm5, %xmm4, %xmm4                 /* sl */
    vaddsd  %xmm0, %xmm2, %xmm6
    vaddsd  %xmm1, %xmm3, %xmm7
    vmaxsd  %xmm7, %xmm6, %xmm6                 /* sr */
    vmovsd  %xmm4, SL_
    vmovsd  %xmm6, SR_

    /* cons(L, ul); cons(R, ur); phys(L,ul,fl); phys(R,ur,fr) */
    leaq    ULB(%rbp), %rdi
    movq    %r8, %rsi
    call    .Lcons
    leaq    URB(%rbp), %rdi
    movq    %r9, %rsi
    call    .Lcons
    leaq    FLB(%rbp), %rdi
    leaq    ULB(%rbp), %rsi
    movq    %r8, %rdx
    call    .Lphys
    leaq    FRB(%rbp), %rdi
    leaq    URB(%rbp), %rsi
    movq    %r9, %rdx
    call    .Lphys

    vmovsd  SL_, %xmm4
    vmovsd  SR_, %xmm6
    vxorpd  %xmm15, %xmm15, %xmm15

    testq   %r13, %r13
    je      .Lhllc

/* ------------------ HLL branch ------------------ */
    vucomisd %xmm15, %xmm4
    ja      .Lcopy_fl                           /* sl > 0 */
    vucomisd %xmm15, %xmm6
    jb      .Lcopy_fr                           /* sr < 0 */
    vmovapd %xmm6, %xmm7
    vsubsd  %xmm4, %xmm7, %xmm7                 /* sr - sl */
    vmovapd %xmm6, %xmm8
    vmulsd  %xmm4, %xmm8, %xmm8                 /* sr*sl */
    xorl    %eax, %eax
.Lhllv:
    leaq    FLB(%rbp), %rcx
    vmovsd  (%rcx,%rax,8), %xmm0
    vmulsd  %xmm6, %xmm0, %xmm0
    leaq    FRB(%rbp), %rcx
    vmovsd  (%rcx,%rax,8), %xmm1
    vmulsd  %xmm4, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    leaq    URB(%rbp), %rcx
    vmovsd  (%rcx,%rax,8), %xmm2
    leaq    ULB(%rbp), %rcx
    vsubsd  (%rcx,%rax,8), %xmm2, %xmm2
    vmulsd  %xmm8, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%rax,8)
    incq    %rax
    cmpq    $5, %rax
    jl      .Lhllv
    jmp     .Lvisc

/* ------------------ HLLC branch ------------------ */
.Lhllc:
    vucomisd %xmm15, %xmm4
    jae     .Lcopy_fl                           /* sl >= 0 */
    vucomisd %xmm15, %xmm6
    jb      .Lcopy_fr                           /* sr < 0 */

    /* lm, rm */
    vmovapd %xmm4, %xmm0
    vsubsd  8(%r8), %xmm0, %xmm0
    vmulsd  0(%r8), %xmm0, %xmm0                /* lm */
    vmovapd %xmm6, %xmm1
    vsubsd  8(%r9), %xmm1, %xmm1
    vmulsd  0(%r9), %xmm1, %xmm1                /* rm */

    /* contact */
    vmovsd  8(%r9), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  8(%r8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vsubsd  %xmm3, %xmm2, %xmm2
    vaddsd  32(%r8), %xmm2, %xmm2
    vsubsd  32(%r9), %xmm2, %xmm2
    vmovapd %xmm1, %xmm3
    vsubsd  %xmm0, %xmm3, %xmm3
    vdivsd  %xmm3, %xmm2, %xmm2                 /* contact */

    /* pstar = lm*(contact - L.vx) + L.pres */
    vmovapd %xmm2, %xmm3
    vsubsd  8(%r8), %xmm3, %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vaddsd  32(%r8), %xmm3, %xmm3               /* pstar */

    vucomisd %xmm15, %xmm2
    jb      .Lhllc_right

    /* star(L, ul, sl, contact, pstar, us) */
    movq    %r8, %rsi
    leaq    ULB(%rbp), %rdi
    vmovapd %xmm4, %xmm10                       /* bound = sl */
    call    .Lstar
    vmovsd  SL_, %xmm4
    xorl    %eax, %eax
.Lhllc_lv:
    leaq    USB(%rbp), %rcx
    vmovsd  (%rcx,%rax,8), %xmm0
    leaq    ULB(%rbp), %rcx
    vsubsd  (%rcx,%rax,8), %xmm0, %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    leaq    FLB(%rbp), %rcx
    vaddsd  (%rcx,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%rax,8)
    incq    %rax
    cmpq    $5, %rax
    jl      .Lhllc_lv
    jmp     .Lvisc

.Lhllc_right:
    movq    %r9, %rsi
    leaq    URB(%rbp), %rdi
    vmovapd %xmm6, %xmm10                       /* bound = sr */
    call    .Lstar
    vmovsd  SR_, %xmm6
    xorl    %eax, %eax
.Lhllc_rv:
    leaq    USB(%rbp), %rcx
    vmovsd  (%rcx,%rax,8), %xmm0
    leaq    URB(%rbp), %rcx
    vsubsd  (%rcx,%rax,8), %xmm0, %xmm0
    vmulsd  %xmm6, %xmm0, %xmm0
    leaq    FRB(%rbp), %rcx
    vaddsd  (%rcx,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%rax,8)
    incq    %rax
    cmpq    $5, %rax
    jl      .Lhllc_rv
    jmp     .Lvisc

.Lcopy_fl:
    leaq    FLB(%rbp), %rcx
    jmp     .Lcopy5
.Lcopy_fr:
    leaq    FRB(%rbp), %rcx
.Lcopy5:
    vmovsd  0(%rcx), %xmm0
    vmovsd  %xmm0, 0(%r15)
    vmovsd  8(%rcx), %xmm0
    vmovsd  %xmm0, 8(%r15)
    vmovsd  16(%rcx), %xmm0
    vmovsd  %xmm0, 16(%r15)
    vmovsd  24(%rcx), %xmm0
    vmovsd  %xmm0, 24(%r15)
    vmovsd  32(%rcx), %xmm0
    vmovsd  %xmm0, 32(%r15)

/* ---------------- artificial viscosity ---------------- */
.Lvisc:
    vmovsd  CVIS_, %xmm14
    vxorpd  %xmm15, %xmm15, %xmm15
    vucomisd %xmm15, %xmm14
    jp      .Lvisc_do
    je      .Lshift
.Lvisc_do:
    movq    CC_, %rbx
    leaq    3(%rbx), %rax
    imulq   $56, %rax, %rax
    addq    QB_, %rax
    movq    %rax, %r14                          /* b = &Q(c,0) */
    leaq    -56(%rax), %r13                     /* a = &Q(c-1,0) */

    vmovsd  8(%r13), %xmm0
    vsubsd  8(%r14), %xmm0, %xmm0               /* d */
    vmaxsd  %xmm15, %xmm0, %xmm0                /* d > 0 ? d : 0 */
    vmulsd  %xmm14, %xmm0, %xmm0                /* nu */
    vmovsd  %xmm0, NU_

    leaq    UAB(%rbp), %rdi
    movq    %r13, %rsi
    call    .Lcons
    leaq    UBB(%rbp), %rdi
    movq    %r14, %rsi
    call    .Lcons

    vmovsd  NU_, %xmm14
    xorl    %eax, %eax
.Lviscv:
    leaq    UAB(%rbp), %rcx
    vmovsd  (%rcx,%rax,8), %xmm0
    leaq    UBB(%rbp), %rcx
    vsubsd  (%rcx,%rax,8), %xmm0, %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vaddsd  (%r15,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%rax,8)
    incq    %rax
    cmpq    $5, %rax
    jl      .Lviscv

/* ---------------- prevp = qp ---------------- */
.Lshift:
    leaq    QPB(%rbp), %rsi
    leaq    PREVP(%rbp), %rdi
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
    vmovsd  40(%rsi), %xmm0
    vmovsd  %xmm0, 40(%rdi)
    vmovsd  48(%rsi), %xmm0
    vmovsd  %xmm0, 48(%rdi)

    incq    CC_
    jmp     .Lcloop

.Ldone:
    movq    SVBX_, %rbx
    movq    SV12_, %r12
    movq    SV13_, %r13
    movq    SV14_, %r14
    movq    SV15_, %r15
    vzeroupper
    movq    %rbp, %rsp
    popq    %rbp
    ret

/* ===================== local helpers (internal, not ABI) ===================== */

/* .Lcons: rdi = out u[5], rsi = in q[7].  Clobbers xmm0-xmm4. */
.Lcons:
    vmovsd  0(%rsi), %xmm0                      /* dens */
    vmovsd  8(%rsi), %xmm1                      /* vx */
    vmovsd  16(%rsi), %xmm2                     /* vy */
    vmovsd  24(%rsi), %xmm3                     /* vz */
    vmovsd  %xmm0, 0(%rdi)
    vmulsd  %xmm0, %xmm1, %xmm4
    vmovsd  %xmm4, 8(%rdi)
    vmulsd  %xmm0, %xmm2, %xmm4
    vmovsd  %xmm4, 16(%rdi)
    vmulsd  %xmm0, %xmm3, %xmm4
    vmovsd  %xmm4, 24(%rdi)
    vmulsd  %xmm1, %xmm1, %xmm1
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm3, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmulsd  .L05(%rip), %xmm1, %xmm1
    vaddsd  48(%rsi), %xmm1, %xmm1              /* + RHOE */
    vmovsd  %xmm1, 32(%rdi)
    ret

/* .Lphys: rdi = out f[5], rsi = u[5], rdx = q[7].  Clobbers xmm0-xmm2. */
.Lphys:
    vmovsd  8(%rdx), %xmm0                      /* un */
    vmovsd  32(%rdx), %xmm1                     /* pres */
    vmovsd  0(%rsi), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, 0(%rdi)
    vmovsd  8(%rsi), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, 8(%rdi)
    vmovsd  16(%rsi), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, 16(%rdi)
    vmovsd  24(%rsi), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, 24(%rdi)
    vmovsd  32(%rsi), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, 32(%rdi)
    ret

/* .Lstar: rsi = q[7], rdi = u[5], xmm10 = bound, xmm2 = contact, xmm3 = pstar.
 * Writes us[] at USB(%rbp).  Clobbers xmm0,xmm1,xmm5,xmm8,xmm9,xmm11, rcx. */
.Lstar:
    vmovsd  8(%rsi), %xmm0                      /* un */
    vmovapd %xmm10, %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1                 /* numer = bound - un */
    vmovapd %xmm10, %xmm5
    vsubsd  %xmm2, %xmm5, %xmm5                 /* denom = bound - contact */
    leaq    USB(%rbp), %rcx

    vmovsd  0(%rsi), %xmm8                      /* dens */
    vmulsd  %xmm1, %xmm8, %xmm8
    vdivsd  %xmm5, %xmm8, %xmm8                 /* us[0] */
    vmovsd  %xmm8, 0(%rcx)

    vmovsd  16(%rdi), %xmm9
    vmulsd  %xmm1, %xmm9, %xmm9
    vdivsd  %xmm5, %xmm9, %xmm9
    vmovsd  %xmm9, 16(%rcx)                     /* us[2] */

    vmovsd  24(%rdi), %xmm9
    vmulsd  %xmm1, %xmm9, %xmm9
    vdivsd  %xmm5, %xmm9, %xmm9
    vmovsd  %xmm9, 24(%rcx)                     /* us[3] */

    vmulsd  %xmm2, %xmm8, %xmm8
    vmovsd  %xmm8, 8(%rcx)                      /* us[1] */

    vmovsd  32(%rdi), %xmm9                     /* u[4] */
    vmulsd  %xmm1, %xmm9, %xmm9
    vmovapd %xmm3, %xmm11
    vmulsd  %xmm2, %xmm11, %xmm11               /* pstar*contact */
    vaddsd  %xmm11, %xmm9, %xmm9
    vmovsd  32(%rsi), %xmm11                    /* q[PRES] */
    vmulsd  %xmm0, %xmm11, %xmm11
    vsubsd  %xmm11, %xmm9, %xmm9
    vdivsd  %xmm5, %xmm9, %xmm9
    vmovsd  %xmm9, 32(%rcx)                     /* us[4] */
    ret

    .size ni_faceflux, .-ni_faceflux

/* ===================== constants ===================== */
    .section .rodata
    .align 32
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.Lone:    .double 1.0
.L05:     .double 0.5
.L025:    .double 0.25
.L2p0:    .double 2.0
.L3p0:    .double 3.0
.L4p0:    .double 4.0
.L5p0:    .double 5.0
.L7p0:    .double 7.0
.L10p0:   .double 10.0
.L11p0:   .double 11.0
.Lsixth:  .double 0.166666666666666666666666666666666666
.L1312:   .double 1.08333333333333333333333333333333333
.L01:     .double 0.1
.L03:     .double 0.3
.L06:     .double 0.6
.L085:    .double 0.85
.L075:    .double 0.75
.Le99:    .double 1e-99
.L1em36:  .double 1e-36

    .section .note.GNU-stack,"",@progbits
