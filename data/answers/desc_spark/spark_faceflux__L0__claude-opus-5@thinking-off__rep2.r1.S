/* spark_faceflux - x86-64 System V, AT&T syntax, SSE2/AVX */

    .text

/* ============================================================
   Stack frame offsets relative to %rbp.
   NOTE: callee-saved registers are pushed BEFORE %rbp is set up,
   so the whole negative-offset region below %rbp is ours.
   ============================================================ */
#define N_OFF       -8
#define Q_OFF       -16
#define SHOCK_OFF   -24
#define HYB_OFF     -32
#define FLUX_OFF    -40
#define TINY_OFF    -48
#define SDENS_OFF   -56
#define SPRES_OFF   -64
#define CVISC_OFF   -72
#define C_OFF       -80
#define F_OFF       -88
#define HLL_OFF     -96
#define PREVP_OFF   -160       /* 7 doubles */
#define QM_OFF      -224
#define QP_OFF      -288
#define UL_OFF      -352
#define UR_OFF      -416
#define FL_OFF      -480
#define FR_OFF      -544
#define US_OFF      -608
#define S0_OFF      -616
#define S1_OFF      -624
#define S2_OFF      -632
#define S3_OFF      -640
#define S4_OFF      -648
#define B1_OFF      -656
#define B2_OFF      -664
#define B3_OFF      -672
#define SL_OFF      -680
#define SR_OFF      -688
#define QS_OFF      -696
#define PS_OFF      -704
#define NL_OFF      -712
#define DL_OFF      -720
#define NR_OFF      -728
#define DR_OFF      -736
#define RA_OFF      -744
#define RB_OFF      -752

    .globl  spark_faceflux
    .type   spark_faceflux, @function
spark_faceflux:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $848, %rsp
    andq    $-16, %rsp

    movq    %rdi, N_OFF(%rbp)
    movq    %rsi, Q_OFF(%rbp)
    movq    %rdx, SHOCK_OFF(%rbp)
    movq    %rcx, HYB_OFF(%rbp)
    movq    %r8,  FLUX_OFF(%rbp)
    vmovsd  %xmm0, TINY_OFF(%rbp)
    vmovsd  %xmm1, SDENS_OFF(%rbp)
    vmovsd  %xmm2, SPRES_OFF(%rbp)
    vmovsd  %xmm3, CVISC_OFF(%rbp)

    movq    $-1, C_OFF(%rbp)

/* ================= main loop over c = -1 .. n ================= */
.Lmain_loop:
    movq    C_OFF(%rbp), %rax
    cmpq    N_OFF(%rbp), %rax
    jg      .Lmain_done

    /* r12 = &Q(c,0) = q + 56*(c+4) */
    movq    C_OFF(%rbp), %rax
    addq    $4, %rax
    imulq   $56, %rax, %rax
    addq    Q_OFF(%rbp), %rax
    movq    %rax, %r12

/* ---------------- flattening ---------------- */
    vmovsd  .LCone(%rip), %xmm7          /* m = 1.0 */
    leaq    -56(%r12), %rbx              /* &Q(c-1,0) */
    movl    $3, %r13d
.Lflat_loop:
    vmovsd  88(%rbx), %xmm0              /* Q(ii+1,PRES) : 56+32 */
    vsubsd  -24(%rbx), %xmm0, %xmm0      /* Q(ii-1,PRES) : -56+32 */
    vandpd  .LCabs(%rip), %xmm0, %xmm0   /* ad */
    vmovsd  144(%rbx), %xmm1             /* Q(ii+2,PRES): 112+32 */
    vsubsd  -80(%rbx), %xmm1, %xmm1      /* Q(ii-2,PRES): -112+32 */
    vandpd  .LCabs(%rip), %xmm1, %xmm1   /* ad2 */
    vmaxsd  .LC1em99(%rip), %xmm1, %xmm1
    vdivsd  %xmm1, %xmm0, %xmm2          /* beta */
    vmovsd  40(%rbx), %xmm3              /* GAMC */
    vmulsd  32(%rbx), %xmm3, %xmm3       /* *PRES */
    vdivsd  %xmm3, %xmm0, %xmm3          /* z */
    vmovsd  .LCp85(%rip), %xmm4
    vsubsd  %xmm2, %xmm4, %xmm4
    vdivsd  .LCp10(%rip), %xmm4, %xmm4   /* /(0.85-0.75) */
    vminsd  .LCone(%rip), %xmm4, %xmm4
    vxorpd  %xmm5, %xmm5, %xmm5
    vmaxsd  %xmm5, %xmm4, %xmm4          /* f */
    vmovsd  64(%rbx), %xmm6              /* Q(ii+1,VELX): 56+8 */
    vcomisd -48(%rbx), %xmm6             /* Q(ii-1,VELX): -56+8 */
    jae     .Lflat_else
    vmovsd  .LCp75(%rip), %xmm6
    vsubsd  %xmm3, %xmm6, %xmm6
    vdivsd  .LCp50(%rip), %xmm6, %xmm6
    vminsd  .LCone(%rip), %xmm6, %xmm6
    vmaxsd  %xmm6, %xmm4, %xmm4
    jmp     .Lflat_min
.Lflat_else:
    vmovsd  .LCone(%rip), %xmm4
.Lflat_min:
    vminsd  %xmm4, %xmm7, %xmm7
    addq    $56, %rbx
    decl    %r13d
    jnz     .Lflat_loop
    vmovsd  %xmm7, F_OFF(%rbp)

/* ---------------- reconstruct ----------------
   for v = 0..6, using r12 = &Q(c,0), r13 = v  */
    xorl    %r13d, %r13d
.Lrec_loop:
    leaq    (%r12,%r13,8), %rbx
    vmovsd  -112(%rbx), %xmm0            /* s0 */
    vmovsd  -56(%rbx),  %xmm1            /* s1 */
    vmovsd  (%rbx),     %xmm2            /* s2 */
    vmovsd  56(%rbx),   %xmm3            /* s3 */
    vmovsd  112(%rbx),  %xmm4            /* s4 */
    vmovsd  %xmm0, S0_OFF(%rbp)
    vmovsd  %xmm1, S1_OFF(%rbp)
    vmovsd  %xmm2, S2_OFF(%rbp)
    vmovsd  %xmm3, S3_OFF(%rbp)
    vmovsd  %xmm4, S4_OFF(%rbp)

    /* --- b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 --- */
    vmovsd  %xmm1, %xmm1, %xmm5
    vaddsd  %xmm5, %xmm5, %xmm5          /* 2 s1 */
    vsubsd  %xmm5, %xmm0, %xmm6
    vaddsd  %xmm2, %xmm6, %xmm6          /* t */
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .LC13_12(%rip), %xmm6, %xmm6
    vaddsd  %xmm5, %xmm5, %xmm7          /* 4 s1 */
    vsubsd  %xmm7, %xmm0, %xmm7
    vmulsd  .LCthree(%rip), %xmm2, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7          /* u */
    vmulsd  %xmm7, %xmm7, %xmm7
    vmulsd  .LCquarter(%rip), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, B1_OFF(%rbp)

    /* --- b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 --- */
    vmovsd  %xmm2, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm5, %xmm5          /* 2 s2 */
    vsubsd  %xmm5, %xmm1, %xmm6
    vaddsd  %xmm3, %xmm6, %xmm6
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .LC13_12(%rip), %xmm6, %xmm6
    vsubsd  %xmm3, %xmm1, %xmm7
    vmulsd  %xmm7, %xmm7, %xmm7
    vmulsd  .LCquarter(%rip), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, B2_OFF(%rbp)

    /* --- b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 --- */
    vmovsd  %xmm3, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm5, %xmm5          /* 2 s3 */
    vsubsd  %xmm5, %xmm2, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .LC13_12(%rip), %xmm6, %xmm6
    vmulsd  .LCthree(%rip), %xmm2, %xmm7 /* 3 s2 */
    vaddsd  %xmm5, %xmm5, %xmm8          /* 4 s3 */
    vsubsd  %xmm8, %xmm7, %xmm7
    vaddsd  %xmm4, %xmm7, %xmm7          /* u */
    vmulsd  %xmm7, %xmm7, %xmm7
    vmulsd  .LCquarter(%rip), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, B3_OFF(%rbp)

    /* tau = |b1 - b3| */
    vmovsd  B1_OFF(%rbp), %xmm5
    vsubsd  B3_OFF(%rbp), %xmm5, %xmm5
    vandpd  .LCabs(%rip), %xmm5, %xmm5   /* tau */

    /* b1 = 1 + tau/(b1+1e-36) etc. */
    vmovsd  .LC1em36(%rip), %xmm6
    vmovsd  .LCone(%rip), %xmm7

    vmovsd  B1_OFF(%rbp), %xmm8
    vaddsd  %xmm6, %xmm8, %xmm8
    vdivsd  %xmm8, %xmm5, %xmm8
    vaddsd  %xmm7, %xmm8, %xmm8          /* xmm8 = b1 */
    vmovsd  B2_OFF(%rbp), %xmm9
    vaddsd  %xmm6, %xmm9, %xmm9
    vdivsd  %xmm9, %xmm5, %xmm9
    vaddsd  %xmm7, %xmm9, %xmm9          /* xmm9 = b2 */
    vmovsd  B3_OFF(%rbp), %xmm10
    vaddsd  %xmm6, %xmm10, %xmm10
    vdivsd  %xmm10, %xmm5, %xmm10
    vaddsd  %xmm7, %xmm10, %xmm10        /* xmm10 = b3 */

    /* ---- up ---- */
    vmulsd  .LCp1(%rip), %xmm8,  %xmm11  /* a1 = 0.1 b1 */
    vmulsd  .LCp6(%rip), %xmm9,  %xmm12  /* a2 = 0.6 b2 */
    vmulsd  .LCp3(%rip), %xmm10, %xmm13  /* a3 = 0.3 b3 */
    vaddsd  %xmm12, %xmm11, %xmm14
    vaddsd  %xmm13, %xmm14, %xmm14
    vmovsd  .LCone(%rip), %xmm15
    vdivsd  %xmm14, %xmm15, %xmm14       /* inv */
    vmulsd  %xmm14, %xmm11, %xmm11       /* inv*a1 */
    vmulsd  %xmm14, %xmm12, %xmm12       /* inv*a2 */
    vmulsd  %xmm14, %xmm13, %xmm13       /* inv*a3 */

    /* P1 = 2/6 s0 - 7/6 s1 + 11/6 s2 */
    vmulsd  .LC2_6(%rip), %xmm0, %xmm15
    vmovsd  .LCm7_6(%rip), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm15, %xmm15
    vmovsd  .LC11_6(%rip), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm15, %xmm15
    vmulsd  %xmm11, %xmm15, %xmm15       /* term1 */
    /* P2 = -1/6 s1 + 5/6 s2 + 2/6 s3 */
    vmovsd  .LCm1_6(%rip), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vmovsd  .LC5_6(%rip), %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  .LC2_6(%rip), %xmm7
    vmulsd  %xmm3, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm12, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm15, %xmm15
    /* P3 = 2/6 s2 + 5/6 s3 - 1/6 s4 */
    vmovsd  .LC2_6(%rip), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6
    vmovsd  .LC5_6(%rip), %xmm7
    vmulsd  %xmm3, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  .LCm1_6(%rip), %xmm7
    vmulsd  %xmm4, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm13, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm15, %xmm15        /* up (raw) */
    /* up = f*up + (1-f)*s2 */
    vmovsd  F_OFF(%rbp), %xmm6
    vmulsd  %xmm6, %xmm15, %xmm15
    vmovsd  .LCone(%rip), %xmm7
    vsubsd  %xmm6, %xmm7, %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm15, %xmm15        /* up final -> keep in xmm15 */

    /* ---- um ---- a1=0.3 b1, a2=0.6 b2, a3=0.1 b3 */
    vmulsd  .LCp3(%rip), %xmm8,  %xmm11
    vmulsd  .LCp6(%rip), %xmm9,  %xmm12
    vmulsd  .LCp1(%rip), %xmm10, %xmm13
    vaddsd  %xmm12, %xmm11, %xmm14
    vaddsd  %xmm13, %xmm14, %xmm14
    vmovsd  .LCone(%rip), %xmm6
    vdivsd  %xmm14, %xmm6, %xmm14
    vmulsd  %xmm14, %xmm11, %xmm11
    vmulsd  %xmm14, %xmm12, %xmm12
    vmulsd  %xmm14, %xmm13, %xmm13

    /* M1 = -1/6 s0 + 5/6 s1 + 2/6 s2 */
    vmovsd  .LCm1_6(%rip), %xmm6
    vmulsd  %xmm0, %xmm6, %xmm6
    vmovsd  .LC5_6(%rip), %xmm7
    vmulsd  %xmm1, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  .LC2_6(%rip), %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm11, %xmm6, %xmm14        /* accumulate in xmm14 */
    /* M2 = 2/6 s1 + 5/6 s2 - 1/6 s3 */
    vmovsd  .LC2_6(%rip), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vmovsd  .LC5_6(%rip), %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  .LCm1_6(%rip), %xmm7
    vmulsd  %xmm3, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm12, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm14, %xmm14
    /* M3 = 11/6 s2 - 7/6 s3 + 2/6 s4 */
    vmovsd  .LC11_6(%rip), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6
    vmovsd  .LCm7_6(%rip), %xmm7
    vmulsd  %xmm3, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  .LC2_6(%rip), %xmm7
    vmulsd  %xmm4, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm13, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm14, %xmm14        /* um raw */
    /* um = f*um + (1-f)*s2 */
    vmovsd  F_OFF(%rbp), %xmm6
    vmulsd  %xmm6, %xmm14, %xmm14
    vmovsd  .LCone(%rip), %xmm7
    vsubsd  %xmm6, %xmm7, %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm14, %xmm14        /* um final */

    /* monotonicity: if ((up-s2)*(s2-um) <= 0) up = um = s2 */
    vsubsd  %xmm2, %xmm15, %xmm6
    vsubsd  %xmm14, %xmm2, %xmm7
    vmulsd  %xmm7, %xmm6, %xmm6
    vxorpd  %xmm7, %xmm7, %xmm7
    vcomisd %xmm7, %xmm6
    ja      .Lrec_store
    vmovsd  %xmm2, %xmm2, %xmm15
    vmovsd  %xmm2, %xmm2, %xmm14
.Lrec_store:
    leaq    QP_OFF(%rbp), %rax
    vmovsd  %xmm15, (%rax,%r13,8)
    leaq    QM_OFF(%rbp), %rax
    vmovsd  %xmm14, (%rax,%r13,8)

    incq    %r13
    cmpq    $7, %r13
    jl      .Lrec_loop

    /* clamps */
    vmovsd  SDENS_OFF(%rbp), %xmm0
    vmovsd  SPRES_OFF(%rbp), %xmm1
    vmovsd  QP_OFF+0(%rbp), %xmm2
    vmaxsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, QP_OFF+0(%rbp)
    vmovsd  QP_OFF+32(%rbp), %xmm2
    vmaxsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, QP_OFF+32(%rbp)
    vmovsd  QM_OFF+0(%rbp), %xmm2
    vmaxsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, QM_OFF+0(%rbp)
    vmovsd  QM_OFF+32(%rbp), %xmm2
    vmaxsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, QM_OFF+32(%rbp)

/* ---------------- if (c >= 0) : riemann + viscosity ---------------- */
    movq    C_OFF(%rbp), %rax
    testq   %rax, %rax
    js      .Lskip_face

    /* hll = hybrid && (shock[c] || shock[c+1]) */
    xorl    %r14d, %r14d
    cmpq    $0, HYB_OFF(%rbp)
    je      .Lhll_done
    movq    SHOCK_OFF(%rbp), %rdx
    movq    C_OFF(%rbp), %rax
    movq    (%rdx,%rax,8), %rcx
    testq   %rcx, %rcx
    jne     .Lhll_set
    movq    8(%rdx,%rax,8), %rcx
    testq   %rcx, %rcx
    je      .Lhll_done
.Lhll_set:
    movl    $1, %r14d
.Lhll_done:

    /* F = flux + 5*c  -> r15 */
    movq    C_OFF(%rbp), %rax
    imulq   $40, %rax, %rax
    addq    FLUX_OFF(%rbp), %rax
    movq    %rax, %r15

    /* ===== riemann(prevp=L, qm=R, r14=hll, tiny, F=r15) ===== */
    leaq    PREVP_OFF(%rbp), %rbx        /* L */
    leaq    QM_OFF(%rbp), %r13           /* R */

    /* degenerate check */
    vmovsd  TINY_OFF(%rbp), %xmm7
    vxorpd  %xmm6, %xmm6, %xmm6
    /* rL */
    vmovsd  0(%rbx), %xmm0
    vcomisd %xmm0, %xmm7                 /* tiny > rL ? */
    jbe     .Lchk2
    vcomisd %xmm6, %xmm0                 /* rL > 0 ? */
    ja      .Lzeroflux
.Lchk2:
    vmovsd  0(%r13), %xmm0
    vcomisd %xmm0, %xmm7
    jbe     .Lchk3
    vcomisd %xmm6, %xmm0
    ja      .Lzeroflux
.Lchk3:
    vmovsd  32(%rbx), %xmm0
    vcomisd %xmm0, %xmm7
    jbe     .Lchk4
    vcomisd %xmm6, %xmm0
    ja      .Lzeroflux
.Lchk4:
    vmovsd  32(%r13), %xmm0
    vcomisd %xmm0, %xmm7
    jbe     .Lchk_ok
    vcomisd %xmm6, %xmm0
    ja      .Lzeroflux
.Lchk_ok:
    jmp     .Lriem_main

.Lzeroflux:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, 0(%r15)
    vmovsd  %xmm0, 8(%r15)
    vmovsd  %xmm0, 16(%r15)
    vmovsd  %xmm0, 24(%r15)
    vmovsd  %xmm0, 32(%r15)
    jmp     .Lvisc

.Lriem_main:
    /* cL = sqrt(gamcL*pL/rL), cR likewise */
    vmovsd  40(%rbx), %xmm0
    vmulsd  32(%rbx), %xmm0, %xmm0
    vdivsd  0(%rbx), %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0          /* cL */
    vmovsd  40(%r13), %xmm1
    vmulsd  32(%r13), %xmm1, %xmm1
    vdivsd  0(%r13), %xmm1, %xmm1
    vsqrtsd %xmm1, %xmm1, %xmm1          /* cR */

    vmovsd  8(%rbx), %xmm2               /* uL */
    vmovsd  8(%r13), %xmm3               /* uR */
    vsubsd  %xmm0, %xmm2, %xmm4          /* uL-cL */
    vsubsd  %xmm1, %xmm3, %xmm5          /* uR-cR */
    vminsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, SL_OFF(%rbp)
    vaddsd  %xmm0, %xmm2, %xmm4
    vaddsd  %xmm1, %xmm3, %xmm5
    vmaxsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, SR_OFF(%rbp)

    /* UL[] */
    vmovsd  0(%rbx), %xmm0               /* rL */
    vmovsd  %xmm0, UL_OFF+0(%rbp)
    vmovsd  8(%rbx), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm4
    vmovsd  %xmm4, UL_OFF+8(%rbp)
    vmovsd  16(%rbx), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm4
    vmovsd  %xmm4, UL_OFF+16(%rbp)
    vmovsd  24(%rbx), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm4
    vmovsd  %xmm4, UL_OFF+24(%rbp)
    vmulsd  %xmm1, %xmm1, %xmm5
    vmulsd  %xmm2, %xmm2, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  %xmm3, %xmm3, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5          /* u2L */
    vmulsd  .LChalf(%rip), %xmm0, %xmm6
    vmulsd  %xmm5, %xmm6, %xmm6
    vaddsd  48(%rbx), %xmm6, %xmm6       /* + RHOE */
    vmovsd  %xmm6, UL_OFF+32(%rbp)
    /* FL[] */
    vmulsd  %xmm1, %xmm0, %xmm7          /* rL*uL */
    vmovsd  %xmm7, FL_OFF+0(%rbp)
    vmulsd  %xmm1, %xmm7, %xmm4
    vaddsd  32(%rbx), %xmm4, %xmm4
    vmovsd  %xmm4, FL_OFF+8(%rbp)
    vmulsd  %xmm2, %xmm7, %xmm4
    vmovsd  %xmm4, FL_OFF+16(%rbp)
    vmulsd  %xmm3, %xmm7, %xmm4
    vmovsd  %xmm4, FL_OFF+24(%rbp)
    vaddsd  32(%rbx), %xmm6, %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, FL_OFF+32(%rbp)

    /* UR[] / FR[] */
    vmovsd  0(%r13), %xmm0
    vmovsd  %xmm0, UR_OFF+0(%rbp)
    vmovsd  8(%r13), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm4
    vmovsd  %xmm4, UR_OFF+8(%rbp)
    vmovsd  16(%r13), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm4
    vmovsd  %xmm4, UR_OFF+16(%rbp)
    vmovsd  24(%r13), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm4
    vmovsd  %xmm4, UR_OFF+24(%rbp)
    vmulsd  %xmm1, %xmm1, %xmm5
    vmulsd  %xmm2, %xmm2, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  %xmm3, %xmm3, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  .LChalf(%rip), %xmm0, %xmm6
    vmulsd  %xmm5, %xmm6, %xmm6
    vaddsd  48(%r13), %xmm6, %xmm6
    vmovsd  %xmm6, UR_OFF+32(%rbp)
    vmulsd  %xmm1, %xmm0, %xmm7
    vmovsd  %xmm7, FR_OFF+0(%rbp)
    vmulsd  %xmm1, %xmm7, %xmm4
    vaddsd  32(%r13), %xmm4, %xmm4
    vmovsd  %xmm4, FR_OFF+8(%rbp)
    vmulsd  %xmm2, %xmm7, %xmm4
    vmovsd  %xmm4, FR_OFF+16(%rbp)
    vmulsd  %xmm3, %xmm7, %xmm4
    vmovsd  %xmm4, FR_OFF+24(%rbp)
    vaddsd  32(%r13), %xmm6, %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, FR_OFF+32(%rbp)

    testl   %r14d, %r14d
    je      .Lhllc

/* ---------------- HLL branch ---------------- */
    vxorpd  %xmm7, %xmm7, %xmm7
    vmovsd  SL_OFF(%rbp), %xmm0
    vcomisd %xmm7, %xmm0
    ja      .Lcopy_FL
    vmovsd  SR_OFF(%rbp), %xmm1
    vcomisd %xmm1, %xmm7                 /* 0 > SR ? */
    ja      .Lcopy_FR
    /* average state */
    vmovsd  SR_OFF(%rbp), %xmm1
    vmovsd  SL_OFF(%rbp), %xmm0
    vsubsd  %xmm0, %xmm1, %xmm2          /* SR - SL */
    vmulsd  %xmm0, %xmm1, %xmm3          /* SR*SL */
    xorl    %eax, %eax
.Lhll_vloop:
    leaq    FL_OFF(%rbp), %rcx
    vmovsd  (%rcx,%rax,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4          /* SR*FL */
    leaq    FR_OFF(%rbp), %rcx
    vmovsd  (%rcx,%rax,8), %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5          /* SL*FR */
    vsubsd  %xmm5, %xmm4, %xmm4
    leaq    UR_OFF(%rbp), %rcx
    vmovsd  (%rcx,%rax,8), %xmm5
    leaq    UL_OFF(%rbp), %rcx
    vsubsd  (%rcx,%rax,8), %xmm5, %xmm5  /* UR-UL */
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vdivsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, (%r15,%rax,8)
    incq    %rax
    cmpq    $5, %rax
    jl      .Lhll_vloop
    jmp     .Lvisc

.Lcopy_FL:
    xorl    %eax, %eax
    leaq    FL_OFF(%rbp), %rcx
.Lcf1:
    vmovsd  (%rcx,%rax,8), %xmm0
    vmovsd  %xmm0, (%r15,%rax,8)
    incq    %rax
    cmpq    $5, %rax
    jl      .Lcf1
    jmp     .Lvisc

.Lcopy_FR:
    xorl    %eax, %eax
    leaq    FR_OFF(%rbp), %rcx
.Lcf2:
    vmovsd  (%rcx,%rax,8), %xmm0
    vmovsd  %xmm0, (%r15,%rax,8)
    incq    %rax
    cmpq    $5, %rax
    jl      .Lcf2
    jmp     .Lvisc

/* ---------------- HLLC branch ---------------- */
.Lhllc:
    vxorpd  %xmm7, %xmm7, %xmm7
    vmovsd  SL_OFF(%rbp), %xmm0
    vcomisd %xmm7, %xmm0
    jae     .Lcopy_FL                     /* SL >= 0 */

    /* qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR)
            / (rR*(SR-uR) - rL*(SL-uL)) */
    vmovsd  0(%rbx), %xmm8               /* rL */
    vmovsd  8(%rbx), %xmm9               /* uL */
    vmovsd  0(%r13), %xmm10              /* rR */
    vmovsd  8(%r13), %xmm11              /* uR */
    vmovsd  SL_OFF(%rbp), %xmm12
    vsubsd  %xmm9, %xmm12, %xmm12        /* nL = SL-uL */
    vmovsd  %xmm12, NL_OFF(%rbp)
    vmovsd  SR_OFF(%rbp), %xmm13
    vsubsd  %xmm11, %xmm13, %xmm13       /* nR = SR-uR */
    vmovsd  %xmm13, NR_OFF(%rbp)

    vmulsd  %xmm11, %xmm10, %xmm0        /* rR*uR */
    vmulsd  %xmm13, %xmm0, %xmm0         /* *(SR-uR) */
    vmulsd  %xmm9, %xmm8, %xmm1          /* rL*uL */
    vmulsd  %xmm12, %xmm1, %xmm1         /* *(SL-uL) */
    vsubsd  %xmm1, %xmm0, %xmm0
    vaddsd  32(%rbx), %xmm0, %xmm0       /* + pL */
    vsubsd  32(%r13), %xmm0, %xmm0       /* - pR */
    vmulsd  %xmm13, %xmm10, %xmm1        /* rR*(SR-uR) */
    vmulsd  %xmm12, %xmm8,  %xmm2        /* rL*(SL-uL) */
    vsubsd  %xmm2, %xmm1, %xmm1
    vdivsd  %xmm1, %xmm0, %xmm0          /* qs */
    vmovsd  %xmm0, QS_OFF(%rbp)

    vmovsd  SL_OFF(%rbp), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1          /* dL = SL-qs */
    vmovsd  %xmm1, DL_OFF(%rbp)
    vmovsd  SR_OFF(%rbp), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1          /* dR = SR-qs */
    vmovsd  %xmm1, DR_OFF(%rbp)

    /* ps = rL*nL*(qs-uL) + pL */
    vsubsd  %xmm9, %xmm0, %xmm2
    vmulsd  %xmm12, %xmm2, %xmm2
    vmulsd  %xmm8, %xmm2, %xmm2
    vaddsd  32(%rbx), %xmm2, %xmm2
    vmovsd  %xmm2, PS_OFF(%rbp)

    vxorpd  %xmm7, %xmm7, %xmm7
    vmovsd  QS_OFF(%rbp), %xmm0
    vcomisd %xmm7, %xmm0
    jae     .Lhllc_left
    vmovsd  SR_OFF(%rbp), %xmm0
    vcomisd %xmm7, %xmm0
    jae     .Lhllc_right
    jmp     .Lcopy_FR

.Lhllc_left:
    /* S = SL, U = UL, FF = FL, n = nL, d = dL, p = pL, u = uL */
    vmovsd  NL_OFF(%rbp), %xmm1
    vmovsd  DL_OFF(%rbp), %xmm2
    vdivsd  %xmm2, %xmm1, %xmm3          /* nL/dL */
    vmovsd  QS_OFF(%rbp), %xmm0
    vmovsd  UL_OFF+0(%rbp), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, US_OFF+0(%rbp)
    vmulsd  %xmm0, %xmm4, %xmm5
    vmovsd  %xmm5, US_OFF+8(%rbp)
    vmovsd  UL_OFF+16(%rbp), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, US_OFF+16(%rbp)
    vmovsd  UL_OFF+24(%rbp), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, US_OFF+24(%rbp)
    vmovsd  UL_OFF+32(%rbp), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  PS_OFF(%rbp), %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5          /* ps*qs */
    vmovsd  32(%rbx), %xmm6
    vmulsd  8(%rbx), %xmm6, %xmm6        /* pL*uL */
    vsubsd  %xmm6, %xmm5, %xmm5
    vdivsd  %xmm2, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, US_OFF+32(%rbp)
    /* F = FL + SL*(US - UL) */
    vmovsd  SL_OFF(%rbp), %xmm7
    leaq    UL_OFF(%rbp), %rcx
    leaq    FL_OFF(%rbp), %rdx
    jmp     .Lhllc_final

.Lhllc_right:
    vmovsd  NR_OFF(%rbp), %xmm1
    vmovsd  DR_OFF(%rbp), %xmm2
    vdivsd  %xmm2, %xmm1, %xmm3
    vmovsd  QS_OFF(%rbp), %xmm0
    vmovsd  UR_OFF+0(%rbp), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, US_OFF+0(%rbp)
    vmulsd  %xmm0, %xmm4, %xmm5
    vmovsd  %xmm5, US_OFF+8(%rbp)
    vmovsd  UR_OFF+16(%rbp), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, US_OFF+16(%rbp)
    vmovsd  UR_OFF+24(%rbp), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, US_OFF+24(%rbp)
    vmovsd  UR_OFF+32(%rbp), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  PS_OFF(%rbp), %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5
    vmovsd  32(%r13), %xmm6
    vmulsd  8(%r13), %xmm6, %xmm6        /* pR*uR */
    vsubsd  %xmm6, %xmm5, %xmm5
    vdivsd  %xmm2, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, US_OFF+32(%rbp)
    vmovsd  SR_OFF(%rbp), %xmm7
    leaq    UR_OFF(%rbp), %rcx
    leaq    FR_OFF(%rbp), %rdx

.Lhllc_final:
    leaq    US_OFF(%rbp), %rsi
    xorl    %eax, %eax
.Lhllc_vloop:
    vmovsd  (%rsi,%rax,8), %xmm0
    vsubsd  (%rcx,%rax,8), %xmm0, %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%rax,8)
    incq    %rax
    cmpq    $5, %rax
    jl      .Lhllc_vloop

/* ---------------- artificial viscosity ---------------- */
.Lvisc:
    /* a = &Q(c-1,0) = r12 - 56 ; b = &Q(c,0) = r12 */
    leaq    -56(%r12), %rbx              /* a */
    movq    %r12, %r13                   /* b */

    /* d = -(b[VELX] - a[VELX]) ; avisc = cvisc * max(d,0) */
    vmovsd  8(%rbx), %xmm0
    vsubsd  8(%r13), %xmm0, %xmm0        /* a - b = -(b-a) */
    vxorpd  %xmm1, %xmm1, %xmm1
    vmaxsd  %xmm1, %xmm0, %xmm0
    vmulsd  CVISC_OFF(%rbp), %xmm0, %xmm15   /* avisc */

    /* ea */
    vmovsd  8(%rbx), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm4
    vmovsd  16(%rbx), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  24(%rbx), %xmm3
    vmulsd  %xmm3, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  0(%rbx), %xmm0               /* a dens */
    vmulsd  .LChalf(%rip), %xmm0, %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  48(%rbx), %xmm5, %xmm13      /* ea */

    /* eb */
    vmovsd  8(%r13), %xmm6
    vmulsd  %xmm6, %xmm6, %xmm4
    vmovsd  16(%r13), %xmm7
    vmulsd  %xmm7, %xmm7, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  24(%r13), %xmm8
    vmulsd  %xmm8, %xmm8, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  0(%r13), %xmm9               /* b dens */
    vmulsd  .LChalf(%rip), %xmm9, %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  48(%r13), %xmm5, %xmm14      /* eb */

    /* F[0] += avisc*(ra - rb) */
    vsubsd  %xmm9, %xmm0, %xmm4
    vmulsd  %xmm15, %xmm4, %xmm4
    vaddsd  0(%r15), %xmm4, %xmm4
    vmovsd  %xmm4, 0(%r15)
    /* F[1] += avisc*(ra*uxa - rb*uxb) */
    vmulsd  %xmm0, %xmm1, %xmm4
    vmulsd  %xmm9, %xmm6, %xmm5
    vsubsd  %xmm5, %xmm4, %xmm4
    vmulsd  %xmm15, %xmm4, %xmm4
    vaddsd  8(%r15), %xmm4, %xmm4
    vmovsd  %xmm4, 8(%r15)
    /* F[2] */
    vmulsd  %xmm0, %xmm2, %xmm4
    vmulsd  %xmm9, %xmm7, %xmm5
    vsubsd  %xmm5, %xmm4, %xmm4
    vmulsd  %xmm15, %xmm4, %xmm4
    vaddsd  16(%r15), %xmm4, %xmm4
    vmovsd  %xmm4, 16(%r15)
    /* F[3] */
    vmulsd  %xmm0, %xmm3, %xmm4
    vmulsd  %xmm9, %xmm8, %xmm5
    vsubsd  %xmm5, %xmm4, %xmm4
    vmulsd  %xmm15, %xmm4, %xmm4
    vaddsd  24(%r15), %xmm4, %xmm4
    vmovsd  %xmm4, 24(%r15)
    /* F[4] += avisc*(ea - eb) */
    vsubsd  %xmm14, %xmm13, %xmm4
    vmulsd  %xmm15, %xmm4, %xmm4
    vaddsd  32(%r15), %xmm4, %xmm4
    vmovsd  %xmm4, 32(%r15)

.Lskip_face:
    /* prevp[0..6] = qp[0..6] */
    vmovsd  QP_OFF+0(%rbp),  %xmm0
    vmovsd  %xmm0, PREVP_OFF+0(%rbp)
    vmovsd  QP_OFF+8(%rbp),  %xmm0
    vmovsd  %xmm0, PREVP_OFF+8(%rbp)
    vmovsd  QP_OFF+16(%rbp), %xmm0
    vmovsd  %xmm0, PREVP_OFF+16(%rbp)
    vmovsd  QP_OFF+24(%rbp), %xmm0
    vmovsd  %xmm0, PREVP_OFF+24(%rbp)
    vmovsd  QP_OFF+32(%rbp), %xmm0
    vmovsd  %xmm0, PREVP_OFF+32(%rbp)
    vmovsd  QP_OFF+40(%rbp), %xmm0
    vmovsd  %xmm0, PREVP_OFF+40(%rbp)
    vmovsd  QP_OFF+48(%rbp), %xmm0
    vmovsd  %xmm0, PREVP_OFF+48(%rbp)

    incq    C_OFF(%rbp)
    jmp     .Lmain_loop

.Lmain_done:
    movq    %rbp, %rsp
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   spark_faceflux, .-spark_faceflux

/* ================= constants ================= */
    .section .rodata
    .align  16
.LCabs:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
    .align  8
.LCone:      .double 1.0
.LCthree:    .double 3.0
.LChalf:     .double 0.5
.LCquarter:  .double 0.25
.LC13_12:    .double 1.0833333333333333
.LC1em99:    .double 1e-99
.LC1em36:    .double 1e-36
.LCp85:      .double 0.85
.LCp75:      .double 0.75
.LCp10:      .double 0.09999999999999998
.LCp50:      .double 0.5
.LCp1:       .double 0.1
.LCp3:       .double 0.3
.LCp6:       .double 0.6
.LC2_6:      .double 0.3333333333333333
.LC5_6:      .double 0.8333333333333334
.LC11_6:     .double 1.8333333333333333
.LCm1_6:     .double -0.16666666666666666
.LCm7_6:     .double -1.1666666666666667

    .section .note.GNU-stack,"",@progbits
