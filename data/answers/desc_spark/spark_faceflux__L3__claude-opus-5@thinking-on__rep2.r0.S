/*
 * spark_faceflux  --  WENO-Z reconstruction + flattening + HLLC/HLL Riemann
 *                     solver + artificial viscosity, x86-64 / System V ABI.
 *
 *  void spark_faceflux(long n, const double *q, const long *shock,
 *                      long hybrid, double tiny, double smalldens,
 *                      double smallpres, double cvisc, double *flux);
 *
 *  rdi = n, rsi = q, rdx = shock, rcx = hybrid,
 *  xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc,
 *  r8  = flux
 */

/* ------------------------------------------------------------------ */
/* stack frame layout (offsets from %rbp; rbp-8..rbp-40 = saved regs)  */
/* ------------------------------------------------------------------ */
    .set O_TINY,   -56
    .set O_SMALLD, -64
    .set O_SMALLP, -72
    .set O_CVISC,  -80
    .set O_HYBRID, -88
    .set O_FLAT,   -96
    .set O_SL,     -104
    .set O_SR,     -112
    .set O_QS,     -120
    .set O_PS,     -128
    .set O_PREVR,  -192      /* 7 doubles : right face state of cell c-1 */
    .set O_CURL,   -256      /* 7 doubles : left  face state of cell c   */
    .set O_CURR,   -320      /* 7 doubles : right face state of cell c   */
    .set O_UL,     -368      /* 5 doubles */
    .set O_UR,     -416      /* 5 doubles */
    .set O_FL,     -464      /* 5 doubles */
    .set O_FR,     -512      /* 5 doubles */

/* ------------------------------------------------------------------ */
/* macro: conserved vector + physical flux + sound speed for one side  */
/*        on exit:  xmm1 = u ,  xmm7 = a                               */
/* ------------------------------------------------------------------ */
    .macro SIDE sb, ub, fb
    vmovsd  \sb+0(%rbp),  %xmm0        /* rho */
    vmovsd  \sb+8(%rbp),  %xmm1        /* u   */
    vmovsd  \sb+16(%rbp), %xmm2        /* v   */
    vmovsd  \sb+24(%rbp), %xmm3        /* w   */
    vmovsd  \sb+32(%rbp), %xmm4        /* p   */
    vmovsd  \sb+40(%rbp), %xmm5        /* g   */
    vmovsd  \sb+48(%rbp), %xmm6        /* e   */
    vmulsd  %xmm4, %xmm5, %xmm7
    vdivsd  %xmm0, %xmm7, %xmm7
    vsqrtsd %xmm7, %xmm7, %xmm7        /* a = sqrt(g p / rho) */
    vmulsd  %xmm1, %xmm1, %xmm8
    vmulsd  %xmm2, %xmm2, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8
    vmulsd  %xmm3, %xmm3, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8        /* u^2+v^2+w^2 */
    vmulsd  .LChalf(%rip), %xmm0, %xmm9
    vmulsd  %xmm9, %xmm8, %xmm8
    vaddsd  %xmm6, %xmm8, %xmm8        /* E */
    vmulsd  %xmm1, %xmm0, %xmm10       /* m = rho u */
    vmovsd  %xmm0,  \ub+0(%rbp)
    vmovsd  %xmm10, \ub+8(%rbp)
    vmulsd  %xmm2, %xmm0, %xmm11
    vmovsd  %xmm11, \ub+16(%rbp)
    vmulsd  %xmm3, %xmm0, %xmm11
    vmovsd  %xmm11, \ub+24(%rbp)
    vmovsd  %xmm8,  \ub+32(%rbp)
    vmovsd  %xmm10, \fb+0(%rbp)
    vmulsd  %xmm1, %xmm10, %xmm11
    vaddsd  %xmm4, %xmm11, %xmm11
    vmovsd  %xmm11, \fb+8(%rbp)
    vmulsd  %xmm2, %xmm10, %xmm11
    vmovsd  %xmm11, \fb+16(%rbp)
    vmulsd  %xmm3, %xmm10, %xmm11
    vmovsd  %xmm11, \fb+24(%rbp)
    vaddsd  %xmm4, %xmm8, %xmm11
    vmulsd  %xmm1, %xmm11, %xmm11
    vmovsd  %xmm11, \fb+32(%rbp)
    .endm

/* ------------------------------------------------------------------ */
/* macro: HLLC star flux for one side, result written to (%r13)        */
/* ------------------------------------------------------------------ */
    .macro STAR sb, ub, fb, so
    vmovsd  \so(%rbp), %xmm0           /* S  */
    vmovsd  O_QS(%rbp), %xmm1          /* qs */
    vsubsd  %xmm1, %xmm0, %xmm2        /* S - qs */
    vmovsd  \sb+8(%rbp), %xmm3         /* u */
    vsubsd  %xmm3, %xmm0, %xmm4
    vdivsd  %xmm2, %xmm4, %xmm4        /* r = (S-u)/(S-qs) */
    vmovsd  \sb+0(%rbp), %xmm5         /* rho */
    vmulsd  %xmm4, %xmm5, %xmm6        /* star0 */
    vmulsd  %xmm1, %xmm6, %xmm7        /* star1 */
    vmovsd  \sb+16(%rbp), %xmm8
    vmulsd  %xmm5, %xmm8, %xmm8
    vmulsd  %xmm4, %xmm8, %xmm8        /* star2 */
    vmovsd  \sb+24(%rbp), %xmm9
    vmulsd  %xmm5, %xmm9, %xmm9
    vmulsd  %xmm4, %xmm9, %xmm9        /* star3 */
    vmovsd  \ub+32(%rbp), %xmm10
    vmulsd  %xmm4, %xmm10, %xmm10      /* E r */
    vmovsd  O_PS(%rbp), %xmm11
    vmulsd  %xmm1, %xmm11, %xmm11      /* ps qs */
    vmovsd  \sb+32(%rbp), %xmm12
    vmulsd  %xmm3, %xmm12, %xmm12      /* p u */
    vsubsd  %xmm12, %xmm11, %xmm11
    vdivsd  %xmm2, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10     /* star4 */
    vsubsd  \ub+0(%rbp), %xmm6, %xmm6
    vmulsd  %xmm0, %xmm6, %xmm6
    vaddsd  \fb+0(%rbp), %xmm6, %xmm6
    vmovsd  %xmm6, 0(%r13)
    vsubsd  \ub+8(%rbp), %xmm7, %xmm7
    vmulsd  %xmm0, %xmm7, %xmm7
    vaddsd  \fb+8(%rbp), %xmm7, %xmm7
    vmovsd  %xmm7, 8(%r13)
    vsubsd  \ub+16(%rbp), %xmm8, %xmm8
    vmulsd  %xmm0, %xmm8, %xmm8
    vaddsd  \fb+16(%rbp), %xmm8, %xmm8
    vmovsd  %xmm8, 16(%r13)
    vsubsd  \ub+24(%rbp), %xmm9, %xmm9
    vmulsd  %xmm0, %xmm9, %xmm9
    vaddsd  \fb+24(%rbp), %xmm9, %xmm9
    vmovsd  %xmm9, 24(%r13)
    vsubsd  \ub+32(%rbp), %xmm10, %xmm10
    vmulsd  %xmm0, %xmm10, %xmm10
    vaddsd  \fb+32(%rbp), %xmm10, %xmm10
    vmovsd  %xmm10, 32(%r13)
    .endm

/* ------------------------------------------------------------------ */
    .text
    .globl  spark_faceflux
    .type   spark_faceflux, @function
spark_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $520, %rsp

    vmovsd  %xmm0, O_TINY(%rbp)
    vmovsd  %xmm1, O_SMALLD(%rbp)
    vmovsd  %xmm2, O_SMALLP(%rbp)
    vmovsd  %xmm3, O_CVISC(%rbp)
    movq    %rcx, O_HYBRID(%rbp)

    leaq    224(%rsi), %rbx            /* qbase : cell i var v -> 56*i+8*v */
    leaq    8(%rdx), %r12              /* &shock[1] : cell i -> 8*i       */
    movq    %r8,  %r13                 /* running flux pointer            */
    movq    %rdi, %r14                 /* n                               */
    movq    $-1,  %r15                 /* c = -1                          */

/* ================================================================== */
.Lcell:
/* ---------------- step 1 : flattening coefficient ------------------ */
    leaq    -1(%r15), %rax
    imulq   $56, %rax, %rax
    addq    %rbx, %rax                 /* &cell(c-1) */
    movl    $3, %ecx
    vmovsd  .LCone(%rip), %xmm7        /* running minimum */
.Lflat_loop:
    vmovsd  88(%rax), %xmm0            /* p[j+1] */
    vsubsd  -24(%rax), %xmm0, %xmm0    /* - p[j-1] */
    vandpd  .LCabs(%rip), %xmm0, %xmm0 /* d */
    vmovsd  144(%rax), %xmm1           /* p[j+2] */
    vsubsd  -80(%rax), %xmm1, %xmm1    /* - p[j-2] */
    vandpd  .LCabs(%rip), %xmm1, %xmm1
    vmaxsd  .LC1em99(%rip), %xmm1, %xmm1
    vdivsd  %xmm1, %xmm0, %xmm2        /* beta */
    vmovsd  40(%rax), %xmm3            /* gamma[j] */
    vmulsd  32(%rax), %xmm3, %xmm3     /* gamma*p   */
    vdivsd  %xmm3, %xmm0, %xmm0        /* z */
    vmovsd  64(%rax), %xmm4            /* u[j+1] */
    vucomisd -48(%rax), %xmm4          /* vs u[j-1] */
    jae     .Lflat_next                /* not decreasing -> value 1 */
    vmovsd  .LC085(%rip), %xmm5
    vsubsd  %xmm2, %xmm5, %xmm5
    vdivsd  .LCden(%rip), %xmm5, %xmm5 /* (0.85-beta)/(0.85-0.75) */
    vxorpd  %xmm6, %xmm6, %xmm6
    vmaxsd  %xmm6, %xmm5, %xmm5
    vminsd  .LCone(%rip), %xmm5, %xmm5
    vmovsd  .LC075(%rip), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1
    vmulsd  .LCtwo(%rip), %xmm1, %xmm1 /* (0.75-z)/0.5 */
    vminsd  .LCone(%rip), %xmm1, %xmm1
    vmaxsd  %xmm1, %xmm5, %xmm5
    vminsd  %xmm5, %xmm7, %xmm7
.Lflat_next:
    addq    $56, %rax
    decl    %ecx
    jnz     .Lflat_loop
    vmovsd  %xmm7, O_FLAT(%rbp)

/* ---------------- step 2 : WENO-Z reconstruction ------------------- */
    imulq   $56, %r15, %r10
    addq    %rbx, %r10                 /* &cell(c) */
    xorl    %r9d, %r9d
.Lrecon_loop:
    vmovsd  -112(%r10,%r9,8), %xmm0    /* s0 */
    vmovsd  -56(%r10,%r9,8),  %xmm1    /* s1 */
    vmovsd  (%r10,%r9,8),     %xmm2    /* s2 */
    vmovsd  56(%r10,%r9,8),   %xmm3    /* s3 */
    vmovsd  112(%r10,%r9,8),  %xmm4    /* s4 */

    /* b1 */
    vaddsd  %xmm1, %xmm1, %xmm8
    vsubsd  %xmm8, %xmm0, %xmm8
    vaddsd  %xmm2, %xmm8, %xmm8
    vmulsd  %xmm8, %xmm8, %xmm8
    vmulsd  .LC1312(%rip), %xmm8, %xmm8
    vmulsd  .LCfour(%rip), %xmm1, %xmm9
    vsubsd  %xmm9, %xmm0, %xmm9
    vmulsd  .LCthree(%rip), %xmm2, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  %xmm9, %xmm9, %xmm9
    vmulsd  .LC025(%rip), %xmm9, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm5        /* b1 */
    /* b2 */
    vaddsd  %xmm2, %xmm2, %xmm8
    vsubsd  %xmm8, %xmm1, %xmm8
    vaddsd  %xmm3, %xmm8, %xmm8
    vmulsd  %xmm8, %xmm8, %xmm8
    vmulsd  .LC1312(%rip), %xmm8, %xmm8
    vsubsd  %xmm3, %xmm1, %xmm9
    vmulsd  %xmm9, %xmm9, %xmm9
    vmulsd  .LC025(%rip), %xmm9, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm6        /* b2 */
    /* b3 */
    vaddsd  %xmm3, %xmm3, %xmm8
    vsubsd  %xmm8, %xmm2, %xmm8
    vaddsd  %xmm4, %xmm8, %xmm8
    vmulsd  %xmm8, %xmm8, %xmm8
    vmulsd  .LC1312(%rip), %xmm8, %xmm8
    vmulsd  .LCthree(%rip), %xmm2, %xmm9
    vmulsd  .LCfour(%rip), %xmm3, %xmm10
    vsubsd  %xmm10, %xmm9, %xmm9
    vaddsd  %xmm4, %xmm9, %xmm9
    vmulsd  %xmm9, %xmm9, %xmm9
    vmulsd  .LC025(%rip), %xmm9, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm7        /* b3 */
    /* tau */
    vsubsd  %xmm7, %xmm5, %xmm8
    vandpd  .LCabs(%rip), %xmm8, %xmm8 /* tau */
    /* c1,c2,c3 */
    vaddsd  .LC1em36(%rip), %xmm5, %xmm9
    vdivsd  %xmm9, %xmm8, %xmm9
    vaddsd  .LCone(%rip), %xmm9, %xmm5
    vaddsd  .LC1em36(%rip), %xmm6, %xmm9
    vdivsd  %xmm9, %xmm8, %xmm9
    vaddsd  .LCone(%rip), %xmm9, %xmm6
    vaddsd  .LC1em36(%rip), %xmm7, %xmm9
    vdivsd  %xmm9, %xmm8, %xmm9
    vaddsd  .LCone(%rip), %xmm9, %xmm7
    /* weights */
    vmulsd  .LC01(%rip), %xmm5, %xmm8  /* 0.1 c1 */
    vmulsd  .LC06(%rip), %xmm6, %xmm9  /* 0.6 c2 */
    vmulsd  .LC03(%rip), %xmm7, %xmm10 /* 0.3 c3 */
    vaddsd  %xmm9, %xmm8, %xmm11
    vaddsd  %xmm10, %xmm11, %xmm11     /* sumR */
    vmulsd  .LC03(%rip), %xmm5, %xmm12 /* 0.3 c1 */
    vmulsd  .LC01(%rip), %xmm7, %xmm13 /* 0.1 c3 */
    vaddsd  %xmm9, %xmm12, %xmm14
    vaddsd  %xmm13, %xmm14, %xmm14     /* sumL */

    /* right candidates */
    vaddsd  %xmm0, %xmm0, %xmm5
    vmulsd  .LCseven(%rip), %xmm1, %xmm15
    vsubsd  %xmm15, %xmm5, %xmm5
    vmulsd  .LCeleven(%rip), %xmm2, %xmm15
    vaddsd  %xmm15, %xmm5, %xmm5
    vdivsd  .LCsix(%rip), %xmm5, %xmm5 /* r1 */
    vmulsd  .LCfive(%rip), %xmm2, %xmm6
    vsubsd  %xmm1, %xmm6, %xmm6
    vaddsd  %xmm3, %xmm3, %xmm15
    vaddsd  %xmm15, %xmm6, %xmm6
    vdivsd  .LCsix(%rip), %xmm6, %xmm6 /* r2 */
    vaddsd  %xmm2, %xmm2, %xmm7
    vmulsd  .LCfive(%rip), %xmm3, %xmm15
    vaddsd  %xmm15, %xmm7, %xmm7
    vsubsd  %xmm4, %xmm7, %xmm7
    vdivsd  .LCsix(%rip), %xmm7, %xmm7 /* r3 */
    vmulsd  %xmm8, %xmm5, %xmm15
    vmulsd  %xmm9, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm15, %xmm15
    vmulsd  %xmm10, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm15, %xmm15
    vdivsd  %xmm11, %xmm15, %xmm11     /* right value */

    /* left candidates */
    vmulsd  .LCfive(%rip), %xmm1, %xmm5
    vsubsd  %xmm0, %xmm5, %xmm5
    vaddsd  %xmm2, %xmm2, %xmm15
    vaddsd  %xmm15, %xmm5, %xmm5
    vdivsd  .LCsix(%rip), %xmm5, %xmm5 /* l1 */
    vaddsd  %xmm1, %xmm1, %xmm6
    vmulsd  .LCfive(%rip), %xmm2, %xmm15
    vaddsd  %xmm15, %xmm6, %xmm6
    vsubsd  %xmm3, %xmm6, %xmm6
    vdivsd  .LCsix(%rip), %xmm6, %xmm6 /* l2 */
    vmulsd  .LCeleven(%rip), %xmm2, %xmm7
    vmulsd  .LCseven(%rip), %xmm3, %xmm15
    vsubsd  %xmm15, %xmm7, %xmm7
    vaddsd  %xmm4, %xmm4, %xmm15
    vaddsd  %xmm15, %xmm7, %xmm7
    vdivsd  .LCsix(%rip), %xmm7, %xmm7 /* l3 */
    vmulsd  %xmm12, %xmm5, %xmm15
    vmulsd  %xmm9, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm15, %xmm15
    vmulsd  %xmm13, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm15, %xmm15
    vdivsd  %xmm14, %xmm15, %xmm14     /* left value */

    /* flattening mix */
    vmovsd  O_FLAT(%rbp), %xmm5
    vmovsd  .LCone(%rip), %xmm6
    vsubsd  %xmm5, %xmm6, %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6        /* (1-f) s2 */
    vmulsd  %xmm5, %xmm11, %xmm11
    vaddsd  %xmm6, %xmm11, %xmm11      /* right */
    vmulsd  %xmm5, %xmm14, %xmm14
    vaddsd  %xmm6, %xmm14, %xmm14      /* left  */

    /* monotonicity check */
    vsubsd  %xmm2, %xmm11, %xmm7
    vsubsd  %xmm14, %xmm2, %xmm8
    vmulsd  %xmm8, %xmm7, %xmm7
    vxorpd  %xmm8, %xmm8, %xmm8
    vucomisd %xmm8, %xmm7
    ja      .Lrecon_noclip
    vmovapd %xmm2, %xmm11
    vmovapd %xmm2, %xmm14
.Lrecon_noclip:
    vmovsd  %xmm14, O_CURL(%rbp,%r9,8)
    vmovsd  %xmm11, O_CURR(%rbp,%r9,8)
    incq    %r9
    cmpq    $7, %r9
    jl      .Lrecon_loop

    /* floors on density / pressure */
    vmovsd  O_SMALLD(%rbp), %xmm0
    vmaxsd  O_CURL(%rbp), %xmm0, %xmm1
    vmovsd  %xmm1, O_CURL(%rbp)
    vmaxsd  O_CURR(%rbp), %xmm0, %xmm1
    vmovsd  %xmm1, O_CURR(%rbp)
    vmovsd  O_SMALLP(%rbp), %xmm0
    vmaxsd  O_CURL+32(%rbp), %xmm0, %xmm1
    vmovsd  %xmm1, O_CURL+32(%rbp)
    vmaxsd  O_CURR+32(%rbp), %xmm0, %xmm1
    vmovsd  %xmm1, O_CURR+32(%rbp)

    testq   %r15, %r15
    js      .Lskipface

/* ---------------- step 3 : Riemann solver -------------------------- */
    vmovsd  O_PREVR(%rbp), %xmm0
    vminsd  O_PREVR+32(%rbp), %xmm0, %xmm0
    vminsd  O_CURL(%rbp), %xmm0, %xmm0
    vminsd  O_CURL+32(%rbp), %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vucomisd %xmm1, %xmm0
    jbe     .Lnotiny
    vucomisd O_TINY(%rbp), %xmm0
    jae     .Lnotiny
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, 0(%r13)
    vmovsd  %xmm0, 8(%r13)
    vmovsd  %xmm0, 16(%r13)
    vmovsd  %xmm0, 24(%r13)
    vmovsd  %xmm0, 32(%r13)
    jmp     .Lvisc
.Lnotiny:
    SIDE    O_PREVR, O_UL, O_FL
    vsubsd  %xmm7, %xmm1, %xmm12
    vmovsd  %xmm12, O_SL(%rbp)
    vaddsd  %xmm7, %xmm1, %xmm12
    vmovsd  %xmm12, O_SR(%rbp)
    SIDE    O_CURL, O_UR, O_FR
    vsubsd  %xmm7, %xmm1, %xmm12
    vminsd  O_SL(%rbp), %xmm12, %xmm12
    vmovsd  %xmm12, O_SL(%rbp)
    vaddsd  %xmm7, %xmm1, %xmm12
    vmaxsd  O_SR(%rbp), %xmm12, %xmm12
    vmovsd  %xmm12, O_SR(%rbp)

    cmpq    $0, O_HYBRID(%rbp)
    je      .Lhllc
    movq    %r15, %rax
    cmpq    $0, -8(%r12,%rax,8)
    jne     .Lhll
    cmpq    $0, (%r12,%rax,8)
    jne     .Lhll

/* ----- HLLC ----- */
.Lhllc:
    vmovsd  O_SL(%rbp), %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vucomisd %xmm1, %xmm0
    jae     .Lcpfl                     /* SL >= 0 */
    vmovsd  O_CURL+0(%rbp),  %xmm0     /* rhoR */
    vmovsd  O_CURL+8(%rbp),  %xmm1     /* uR   */
    vmovsd  O_CURL+32(%rbp), %xmm2     /* pR   */
    vmovsd  O_PREVR+0(%rbp), %xmm3     /* rhoL */
    vmovsd  O_PREVR+8(%rbp), %xmm4     /* uL   */
    vmovsd  O_PREVR+32(%rbp),%xmm5     /* pL   */
    vmovsd  O_SR(%rbp), %xmm6
    vsubsd  %xmm1, %xmm6, %xmm6        /* SR-uR */
    vmovsd  O_SL(%rbp), %xmm7
    vsubsd  %xmm4, %xmm7, %xmm7        /* SL-uL */
    vmulsd  %xmm0, %xmm6, %xmm8        /* rhoR(SR-uR) */
    vmulsd  %xmm3, %xmm7, %xmm9        /* rhoL(SL-uL) */
    vmulsd  %xmm1, %xmm8, %xmm10
    vmulsd  %xmm4, %xmm9, %xmm11
    vsubsd  %xmm11, %xmm10, %xmm10
    vaddsd  %xmm5, %xmm10, %xmm10
    vsubsd  %xmm2, %xmm10, %xmm10      /* numerator */
    vsubsd  %xmm9, %xmm8, %xmm12       /* denominator */
    vdivsd  %xmm12, %xmm10, %xmm10     /* qs */
    vmovsd  %xmm10, O_QS(%rbp)
    vsubsd  %xmm4, %xmm10, %xmm13
    vmulsd  %xmm9, %xmm13, %xmm13
    vaddsd  %xmm5, %xmm13, %xmm13      /* ps */
    vmovsd  %xmm13, O_PS(%rbp)
    vxorpd  %xmm14, %xmm14, %xmm14
    vucomisd %xmm14, %xmm10
    jae     .Lstarl                    /* qs >= 0 */
    vmovsd  O_SR(%rbp), %xmm0
    vucomisd %xmm14, %xmm0
    jb      .Lcpfr                     /* SR < 0 */
    STAR    O_CURL, O_UR, O_FR, O_SR
    jmp     .Lvisc
.Lstarl:
    STAR    O_PREVR, O_UL, O_FL, O_SL
    jmp     .Lvisc

/* ----- HLL ----- */
.Lhll:
    vmovsd  O_SL(%rbp), %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vucomisd %xmm1, %xmm0
    ja      .Lcpfl                     /* SL > 0 */
    vmovsd  O_SR(%rbp), %xmm0
    vucomisd %xmm1, %xmm0
    jb      .Lcpfr                     /* SR < 0 */
    vmovsd  O_SL(%rbp), %xmm13
    vmovsd  O_SR(%rbp), %xmm14
    vsubsd  %xmm13, %xmm14, %xmm15     /* SR-SL */
    vmulsd  %xmm14, %xmm13, %xmm12     /* SR*SL */
    xorl    %eax, %eax
.Lhll_loop:
    vmovsd  O_FL(%rbp,%rax,8), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vmovsd  O_FR(%rbp,%rax,8), %xmm1
    vmulsd  %xmm13, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  O_UR(%rbp,%rax,8), %xmm2
    vsubsd  O_UL(%rbp,%rax,8), %xmm2, %xmm2
    vmulsd  %xmm12, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rax,8)
    incq    %rax
    cmpq    $5, %rax
    jl      .Lhll_loop
    jmp     .Lvisc

.Lcpfl:
    xorl    %eax, %eax
.Lcpfl_loop:
    vmovsd  O_FL(%rbp,%rax,8), %xmm0
    vmovsd  %xmm0, (%r13,%rax,8)
    incq    %rax
    cmpq    $5, %rax
    jl      .Lcpfl_loop
    jmp     .Lvisc
.Lcpfr:
    xorl    %eax, %eax
.Lcpfr_loop:
    vmovsd  O_FR(%rbp,%rax,8), %xmm0
    vmovsd  %xmm0, (%r13,%rax,8)
    incq    %rax
    cmpq    $5, %rax
    jl      .Lcpfr_loop

/* ---------------- step 4 : artificial viscosity -------------------- */
.Lvisc:
    vmovsd  -48(%r10), %xmm0           /* uA */
    vsubsd  8(%r10), %xmm0, %xmm0      /* uA-uB */
    vxorpd  %xmm1, %xmm1, %xmm1
    vmaxsd  %xmm1, %xmm0, %xmm0
    vmulsd  O_CVISC(%rbp), %xmm0, %xmm0 /* nu */
    vmovsd  -56(%r10), %xmm1           /* rhoA */
    vmovsd  (%r10), %xmm2              /* rhoB */
    vsubsd  %xmm2, %xmm1, %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vaddsd  0(%r13), %xmm3, %xmm3
    vmovsd  %xmm3, 0(%r13)
    vmovsd  -48(%r10), %xmm4           /* uA */
    vmovsd  8(%r10), %xmm5             /* uB */
    vmulsd  %xmm1, %xmm4, %xmm6
    vmulsd  %xmm2, %xmm5, %xmm7
    vsubsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm0, %xmm6, %xmm6
    vaddsd  8(%r13), %xmm6, %xmm6
    vmovsd  %xmm6, 8(%r13)
    vmovsd  -40(%r10), %xmm8           /* vA */
    vmovsd  16(%r10), %xmm9            /* vB */
    vmulsd  %xmm1, %xmm8, %xmm6
    vmulsd  %xmm2, %xmm9, %xmm7
    vsubsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm0, %xmm6, %xmm6
    vaddsd  16(%r13), %xmm6, %xmm6
    vmovsd  %xmm6, 16(%r13)
    vmovsd  -32(%r10), %xmm10          /* wA */
    vmovsd  24(%r10), %xmm11           /* wB */
    vmulsd  %xmm1, %xmm10, %xmm6
    vmulsd  %xmm2, %xmm11, %xmm7
    vsubsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm0, %xmm6, %xmm6
    vaddsd  24(%r13), %xmm6, %xmm6
    vmovsd  %xmm6, 24(%r13)
    vmulsd  %xmm4, %xmm4, %xmm6
    vmulsd  %xmm8, %xmm8, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm10, %xmm10, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vmulsd  .LChalf(%rip), %xmm6, %xmm6
    vaddsd  -8(%r10), %xmm6, %xmm6     /* EA */
    vmulsd  %xmm5, %xmm5, %xmm7
    vmulsd  %xmm9, %xmm9, %xmm12
    vaddsd  %xmm12, %xmm7, %xmm7
    vmulsd  %xmm11, %xmm11, %xmm12
    vaddsd  %xmm12, %xmm7, %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vmulsd  .LChalf(%rip), %xmm7, %xmm7
    vaddsd  48(%r10), %xmm7, %xmm7     /* EB */
    vsubsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm0, %xmm6, %xmm6
    vaddsd  32(%r13), %xmm6, %xmm6
    vmovsd  %xmm6, 32(%r13)
    addq    $40, %r13

.Lskipface:
    /* prevRight <- curRight */
    vmovupd O_CURR(%rbp), %xmm0
    vmovupd %xmm0, O_PREVR(%rbp)
    vmovupd O_CURR+16(%rbp), %xmm0
    vmovupd %xmm0, O_PREVR+16(%rbp)
    vmovupd O_CURR+32(%rbp), %xmm0
    vmovupd %xmm0, O_PREVR+32(%rbp)
    vmovsd  O_CURR+48(%rbp), %xmm0
    vmovsd  %xmm0, O_PREVR+48(%rbp)

    incq    %r15
    cmpq    %r14, %r15
    jle     .Lcell

    leaq    -40(%rbp), %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   spark_faceflux, .-spark_faceflux

/* ------------------------------------------------------------------ */
    .section .rodata
    .align  16
.LCabs:     .quad 0x7FFFFFFFFFFFFFFF
            .quad 0x7FFFFFFFFFFFFFFF
    .align  8
.LCone:     .quad 0x3FF0000000000000   /* 1.0      */
.LChalf:    .quad 0x3FE0000000000000   /* 0.5      */
.LCtwo:     .quad 0x4000000000000000   /* 2.0      */
.LCthree:   .quad 0x4008000000000000   /* 3.0      */
.LCfour:    .quad 0x4010000000000000   /* 4.0      */
.LCfive:    .quad 0x4014000000000000   /* 5.0      */
.LCsix:     .quad 0x4018000000000000   /* 6.0      */
.LCseven:   .quad 0x401C000000000000   /* 7.0      */
.LCeleven:  .quad 0x4026000000000000   /* 11.0     */
.LC025:     .quad 0x3FD0000000000000   /* 0.25     */
.LC1312:    .quad 0x3FF1555555555555   /* 13.0/12.0*/
.LC01:      .quad 0x3FB999999999999A   /* 0.1      */
.LC03:      .quad 0x3FD3333333333333   /* 0.3      */
.LC06:      .quad 0x3FE3333333333333   /* 0.6      */
.LC075:     .quad 0x3FE8000000000000   /* 0.75     */
.LC085:     .quad 0x3FEB333333333333   /* 0.85     */
.LCden:     .quad 0x3FB9999999999998   /* 0.85-0.75*/
.LC1em36:   .double 1e-36
.LC1em99:   .double 1e-99
    .section .note.GNU-stack,"",@progbits
