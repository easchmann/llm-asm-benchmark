/* spark_faceflux: x86-64 (SysV), AT&T syntax, SSE2/AVX only.
 *
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                     double tiny, double smalldens, double smallpres,
 *                     double cvisc, double *flux)
 */

/* ---- stack frame layout (offsets from %rbp) ------------------------- */
    .set V_N,        -48
    .set V_Q,        -56
    .set V_SHOCK,    -64
    .set V_HYBRID,   -72
    .set V_FLUX,     -80
    .set V_TINY,     -88
    .set V_SDENS,    -96
    .set V_SPRES,   -104
    .set V_CVISC,   -112
    .set V_F0,      -120
    .set V_F1,      -128
    .set V_F2,      -136
    .set V_FC,      -144
    .set V_SL,      -152
    .set V_SR,      -160
    .set V_QSTAR,   -168
    .set V_PSTAR,   -176
    .set V_EL,      -184
    .set V_ER,      -192
    .set V_NL,      -200
    .set V_NR,      -208
    .set V_QPPREV,  -272          /* 7 doubles */
    .set V_QP,      -336          /* 7 doubles */
    .set V_QM,      -400          /* 7 doubles */
    .set V_FLV,     -448          /* 5 doubles  F_L  */
    .set V_FRV,     -512          /* 5 doubles  F_R  */
    .set V_ULV,     -576          /* 5 doubles  U_L  */
    .set V_URV,     -640          /* 5 doubles  U_R  */
    .set V_FR,      -704          /* 5 doubles  F^R  */
    .set V_UST,     -768          /* 5 doubles  U*   */

    .set V_VL, V_QPPREV           /* left face state aliases Qp_prev  */
    .set V_VR, V_QM               /* right face state aliases Qm      */

/* ---- flattening helper: %rbx = &cell(j), result in %xmm0 ----------- */
    .macro FTILDE
    vmovsd   88(%rbx), %xmm0
    vsubsd  -24(%rbx), %xmm0, %xmm0
    vandpd  .LCabs(%rip), %xmm0, %xmm0          /* dp = |p_{j+1}-p_{j-1}| */
    vmovsd  144(%rbx), %xmm1
    vsubsd  -80(%rbx), %xmm1, %xmm1
    vandpd  .LCabs(%rip), %xmm1, %xmm1
    vmaxsd  .LCeta(%rip), %xmm1, %xmm1
    vdivsd  %xmm1, %xmm0, %xmm2                 /* b */
    vmovsd   40(%rbx), %xmm3
    vmulsd   32(%rbx), %xmm3, %xmm3
    vdivsd  %xmm3, %xmm0, %xmm3                 /* Z */
    vmovsd  .LC085(%rip), %xmm4
    vsubsd  %xmm2, %xmm4, %xmm4
    vmulsd  .LC10(%rip), %xmm4, %xmm4
    vminsd  .LC1(%rip), %xmm4, %xmm4
    vxorpd  %xmm5, %xmm5, %xmm5
    vmaxsd  %xmm5, %xmm4, %xmm4                 /* a */
    vmovsd  .LC075(%rip), %xmm6
    vsubsd  %xmm3, %xmm6, %xmm6
    vmulsd  .LC2(%rip), %xmm6, %xmm6
    vminsd  .LC1(%rip), %xmm6, %xmm6
    vmaxsd  %xmm4, %xmm6, %xmm6
    vmovsd  .LC1(%rip), %xmm0
    vmovsd   64(%rbx), %xmm7
    vcomisd -48(%rbx), %xmm7
    jae     99f
    vmovapd %xmm6, %xmm0
99:
    .endm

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
    subq    $1032, %rsp

    movq    %rdi, V_N(%rbp)
    movq    %rsi, V_Q(%rbp)
    movq    %rdx, V_SHOCK(%rbp)
    movq    %rcx, V_HYBRID(%rbp)
    movq    %r8,  V_FLUX(%rbp)
    vmovsd  %xmm0, V_TINY(%rbp)
    vmovsd  %xmm1, V_SDENS(%rbp)
    vmovsd  %xmm2, V_SPRES(%rbp)
    vmovsd  %xmm3, V_CVISC(%rbp)

    movq    %rdi, %r13                  /* n */

    /* prime flattening window for C = -1 : j = -2, -1, 0 */
    leaq    112(%rsi), %rbx             /* &cell(-2) */
    FTILDE
    vmovsd  %xmm0, V_F0(%rbp)
    addq    $56, %rbx
    FTILDE
    vmovsd  %xmm0, V_F1(%rbp)
    addq    $56, %rbx                   /* &cell(0) = &cell(C+1) */
    FTILDE
    vmovsd  %xmm0, V_F2(%rbp)

    leaq    168(%rsi), %r14             /* &cell(C), C = -1 */
    movq    $-1, %r15                   /* C */

/* ===================== main loop over C = -1 .. n ==================== */
.Lloop:
    vmovsd  V_F0(%rbp), %xmm0
    vminsd  V_F1(%rbp), %xmm0, %xmm0
    vminsd  V_F2(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, V_FC(%rbp)

    xorl    %r9d, %r9d
.Lvloop:
    leaq    (%r14,%r9), %r12
    vmovsd  -112(%r12), %xmm8           /* q_{-2} */
    vmovsd   -56(%r12), %xmm9           /* q_{-1} */
    vmovsd     (%r12), %xmm10           /* q_0    */
    vmovsd    56(%r12), %xmm11          /* q_{+1} */
    vmovsd   112(%r12), %xmm12          /* q_{+2} */

    /* beta1 */
    vaddsd  %xmm9, %xmm9, %xmm0
    vsubsd  %xmm0, %xmm8, %xmm0
    vaddsd  %xmm10, %xmm0, %xmm0
    vmulsd  %xmm0, %xmm0, %xmm0
    vmulsd  .LC13_12(%rip), %xmm0, %xmm0
    vmulsd  .LC4(%rip), %xmm9, %xmm1
    vsubsd  %xmm1, %xmm8, %xmm1
    vmulsd  .LC3(%rip), %xmm10, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vmulsd  .LC025(%rip), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm13
    /* beta2 */
    vaddsd  %xmm10, %xmm10, %xmm0
    vsubsd  %xmm0, %xmm9, %xmm0
    vaddsd  %xmm11, %xmm0, %xmm0
    vmulsd  %xmm0, %xmm0, %xmm0
    vmulsd  .LC13_12(%rip), %xmm0, %xmm0
    vsubsd  %xmm11, %xmm9, %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vmulsd  .LC025(%rip), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm14
    /* beta3 */
    vaddsd  %xmm11, %xmm11, %xmm0
    vsubsd  %xmm0, %xmm10, %xmm0
    vaddsd  %xmm12, %xmm0, %xmm0
    vmulsd  %xmm0, %xmm0, %xmm0
    vmulsd  .LC13_12(%rip), %xmm0, %xmm0
    vmulsd  .LC3(%rip), %xmm10, %xmm1
    vmulsd  .LC4(%rip), %xmm11, %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm12, %xmm1, %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vmulsd  .LC025(%rip), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm15

    /* tau5 and r_k = 1 + tau5/(beta_k + 1e-36) */
    vsubsd  %xmm15, %xmm13, %xmm0
    vandpd  .LCabs(%rip), %xmm0, %xmm0
    vmovsd  .LC1em36(%rip), %xmm1
    vmovsd  .LC1(%rip), %xmm2
    vaddsd  %xmm1, %xmm13, %xmm3
    vdivsd  %xmm3, %xmm0, %xmm3
    vaddsd  %xmm2, %xmm3, %xmm13
    vaddsd  %xmm1, %xmm14, %xmm3
    vdivsd  %xmm3, %xmm0, %xmm3
    vaddsd  %xmm2, %xmm3, %xmm14
    vaddsd  %xmm1, %xmm15, %xmm3
    vdivsd  %xmm3, %xmm0, %xmm3
    vaddsd  %xmm2, %xmm3, %xmm15

    /* ---- plus side ---- */
    vmulsd  .LC01(%rip), %xmm13, %xmm3
    vmulsd  .LC06(%rip), %xmm14, %xmm4
    vmulsd  .LC03(%rip), %xmm15, %xmm5
    vaddsd  %xmm4, %xmm3, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    /* P1 */
    vmulsd  .LC1_3(%rip), %xmm8, %xmm0
    vmulsd  .LC7_6(%rip), %xmm9, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmulsd  .LC11_6(%rip), %xmm10, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm3, %xmm0, %xmm7
    /* P2 */
    vmulsd  .LC5_6(%rip), %xmm10, %xmm0
    vmulsd  .LC1_6(%rip), %xmm9, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmulsd  .LC1_3(%rip), %xmm11, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm7, %xmm7
    /* P3 */
    vmulsd  .LC1_3(%rip), %xmm10, %xmm0
    vmulsd  .LC5_6(%rip), %xmm11, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  .LC1_6(%rip), %xmm12, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm7, %xmm7
    vdivsd  %xmm6, %xmm7, %xmm7              /* weno q+ */

    /* ---- minus side ---- */
    vmulsd  .LC03(%rip), %xmm13, %xmm3
    vmulsd  .LC06(%rip), %xmm14, %xmm4
    vmulsd  .LC01(%rip), %xmm15, %xmm5
    vaddsd  %xmm4, %xmm3, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    /* M1 */
    vmulsd  .LC5_6(%rip), %xmm9, %xmm0
    vmulsd  .LC1_6(%rip), %xmm8, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmulsd  .LC1_3(%rip), %xmm10, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm3, %xmm0, %xmm2
    /* M2 */
    vmulsd  .LC1_3(%rip), %xmm9, %xmm0
    vmulsd  .LC5_6(%rip), %xmm10, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  .LC1_6(%rip), %xmm11, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    /* M3 */
    vmulsd  .LC11_6(%rip), %xmm10, %xmm0
    vmulsd  .LC7_6(%rip), %xmm11, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmulsd  .LC1_3(%rip), %xmm12, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    vdivsd  %xmm6, %xmm2, %xmm2              /* weno q- */

    /* flattening blend */
    vmovsd  V_FC(%rbp), %xmm6
    vmovsd  .LC1(%rip), %xmm5
    vsubsd  %xmm6, %xmm5, %xmm5
    vmulsd  %xmm5, %xmm10, %xmm4             /* (1-f) q0 */
    vmulsd  %xmm6, %xmm7, %xmm7
    vaddsd  %xmm4, %xmm7, %xmm7
    vmulsd  %xmm6, %xmm2, %xmm2
    vaddsd  %xmm4, %xmm2, %xmm2
    /* monotonicity */
    vsubsd  %xmm10, %xmm7, %xmm0
    vsubsd  %xmm2, %xmm10, %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vcomisd %xmm1, %xmm0
    ja      .Lkeep
    vmovapd %xmm10, %xmm7
    vmovapd %xmm10, %xmm2
.Lkeep:
    vmovsd  %xmm7, V_QP(%rbp,%r9)
    vmovsd  %xmm2, V_QM(%rbp,%r9)
    addq    $8, %r9
    cmpq    $56, %r9
    jl      .Lvloop

    testq   %r15, %r15
    js      .Lnoface

/* ======================== face f = C =============================== */
    /* clamp densities / pressures */
    vmovsd  V_VL(%rbp), %xmm0
    vmaxsd  V_SDENS(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, V_VL(%rbp)
    vmovsd  V_VL+32(%rbp), %xmm0
    vmaxsd  V_SPRES(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, V_VL+32(%rbp)
    vmovsd  V_VR(%rbp), %xmm0
    vmaxsd  V_SDENS(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, V_VR(%rbp)
    vmovsd  V_VR+32(%rbp), %xmm0
    vmaxsd  V_SPRES(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, V_VR+32(%rbp)

    /* zero-flux test */
    vmovsd  V_TINY(%rbp), %xmm7
    vmovsd  V_VL(%rbp), %xmm0
    vcomisd %xmm7, %xmm0
    jb      .Lzero
    vmovsd  V_VL+32(%rbp), %xmm0
    vcomisd %xmm7, %xmm0
    jb      .Lzero
    vmovsd  V_VR(%rbp), %xmm0
    vcomisd %xmm7, %xmm0
    jb      .Lzero
    vmovsd  V_VR+32(%rbp), %xmm0
    vcomisd %xmm7, %xmm0
    jb      .Lzero

    /* sound speeds and signal speeds */
    vmovsd  V_VL+40(%rbp), %xmm0
    vmulsd  V_VL+32(%rbp), %xmm0, %xmm0
    vdivsd  V_VL(%rbp), %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0                 /* cL */
    vmovsd  V_VR+40(%rbp), %xmm1
    vmulsd  V_VR+32(%rbp), %xmm1, %xmm1
    vdivsd  V_VR(%rbp), %xmm1, %xmm1
    vsqrtsd %xmm1, %xmm1, %xmm1                 /* cR */
    vmovsd  V_VL+8(%rbp), %xmm2
    vmovsd  V_VR+8(%rbp), %xmm3
    vsubsd  %xmm0, %xmm2, %xmm4
    vsubsd  %xmm1, %xmm3, %xmm5
    vminsd  %xmm5, %xmm4, %xmm6
    vmovsd  %xmm6, V_SL(%rbp)
    vaddsd  %xmm0, %xmm2, %xmm4
    vaddsd  %xmm1, %xmm3, %xmm5
    vmaxsd  %xmm5, %xmm4, %xmm6
    vmovsd  %xmm6, V_SR(%rbp)

    /* ---- left state conserved vars and flux ---- */
    vmovsd  V_VL+8(%rbp), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm0
    vmovsd  V_VL+16(%rbp), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  V_VL+24(%rbp), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  V_VL(%rbp), %xmm0, %xmm0
    vmulsd  .LC05(%rip), %xmm0, %xmm0
    vaddsd  V_VL+48(%rbp), %xmm0, %xmm0         /* E_L */
    vmovsd  %xmm0, V_EL(%rbp)
    vmovsd  V_VL(%rbp), %xmm3
    vmovsd  %xmm3, V_ULV(%rbp)
    vmulsd  %xmm1, %xmm3, %xmm4                 /* m = rho*u */
    vmovsd  %xmm4, V_ULV+8(%rbp)
    vmovsd  V_VL+16(%rbp), %xmm5
    vmulsd  %xmm5, %xmm3, %xmm6
    vmovsd  %xmm6, V_ULV+16(%rbp)
    vmovsd  V_VL+24(%rbp), %xmm6
    vmulsd  %xmm6, %xmm3, %xmm7
    vmovsd  %xmm7, V_ULV+24(%rbp)
    vmovsd  %xmm0, V_ULV+32(%rbp)
    vmovsd  %xmm4, V_FLV(%rbp)
    vmulsd  %xmm1, %xmm4, %xmm2
    vaddsd  V_VL+32(%rbp), %xmm2, %xmm2
    vmovsd  %xmm2, V_FLV+8(%rbp)
    vmulsd  %xmm5, %xmm4, %xmm2
    vmovsd  %xmm2, V_FLV+16(%rbp)
    vmulsd  %xmm6, %xmm4, %xmm2
    vmovsd  %xmm2, V_FLV+24(%rbp)
    vaddsd  V_VL+32(%rbp), %xmm0, %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, V_FLV+32(%rbp)

    /* ---- right state conserved vars and flux ---- */
    vmovsd  V_VR+8(%rbp), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm0
    vmovsd  V_VR+16(%rbp), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  V_VR+24(%rbp), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  V_VR(%rbp), %xmm0, %xmm0
    vmulsd  .LC05(%rip), %xmm0, %xmm0
    vaddsd  V_VR+48(%rbp), %xmm0, %xmm0         /* E_R */
    vmovsd  %xmm0, V_ER(%rbp)
    vmovsd  V_VR(%rbp), %xmm3
    vmovsd  %xmm3, V_URV(%rbp)
    vmulsd  %xmm1, %xmm3, %xmm4
    vmovsd  %xmm4, V_URV+8(%rbp)
    vmovsd  V_VR+16(%rbp), %xmm5
    vmulsd  %xmm5, %xmm3, %xmm6
    vmovsd  %xmm6, V_URV+16(%rbp)
    vmovsd  V_VR+24(%rbp), %xmm6
    vmulsd  %xmm6, %xmm3, %xmm7
    vmovsd  %xmm7, V_URV+24(%rbp)
    vmovsd  %xmm0, V_URV+32(%rbp)
    vmovsd  %xmm4, V_FRV(%rbp)
    vmulsd  %xmm1, %xmm4, %xmm2
    vaddsd  V_VR+32(%rbp), %xmm2, %xmm2
    vmovsd  %xmm2, V_FRV+8(%rbp)
    vmulsd  %xmm5, %xmm4, %xmm2
    vmovsd  %xmm2, V_FRV+16(%rbp)
    vmulsd  %xmm6, %xmm4, %xmm2
    vmovsd  %xmm2, V_FRV+24(%rbp)
    vaddsd  V_VR+32(%rbp), %xmm0, %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, V_FRV+32(%rbp)

    /* ---- q*, p* ---- */
    vmovsd  V_SR(%rbp), %xmm0
    vsubsd  V_VR+8(%rbp), %xmm0, %xmm0          /* N_R */
    vmovsd  %xmm0, V_NR(%rbp)
    vmovsd  V_SL(%rbp), %xmm1
    vsubsd  V_VL+8(%rbp), %xmm1, %xmm1          /* N_L */
    vmovsd  %xmm1, V_NL(%rbp)
    vmulsd  V_VR(%rbp), %xmm0, %xmm2            /* rhoR NR */
    vmulsd  V_VL(%rbp), %xmm1, %xmm3            /* rhoL NL */
    vsubsd  %xmm3, %xmm2, %xmm4                 /* denom */
    vmulsd  V_VR+8(%rbp), %xmm2, %xmm5
    vmulsd  V_VL+8(%rbp), %xmm3, %xmm6
    vsubsd  %xmm6, %xmm5, %xmm5
    vaddsd  V_VL+32(%rbp), %xmm5, %xmm5
    vsubsd  V_VR+32(%rbp), %xmm5, %xmm5
    vdivsd  %xmm4, %xmm5, %xmm5                 /* q* */
    vmovsd  %xmm5, V_QSTAR(%rbp)
    vsubsd  V_VL+8(%rbp), %xmm5, %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vaddsd  V_VL+32(%rbp), %xmm0, %xmm0         /* p* */
    vmovsd  %xmm0, V_PSTAR(%rbp)

    /* ---- select flux ---- */
    movq    V_SHOCK(%rbp), %rax
    movq    (%rax,%r15,8), %rcx
    orq     8(%rax,%r15,8), %rcx                /* H */
    movq    V_HYBRID(%rbp), %rdx
    testq   %rdx, %rdx
    je      .Lplain
    testq   %rcx, %rcx
    je      .Lplain

    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  V_SL(%rbp), %xmm0
    vcomisd %xmm1, %xmm0
    ja      .LcopyFL
    vmovsd  V_SR(%rbp), %xmm0
    vcomisd %xmm1, %xmm0
    jb      .LcopyFR
    /* HLLE average */
    vmovsd  V_SR(%rbp), %xmm8
    vmovsd  V_SL(%rbp), %xmm9
    vsubsd  %xmm9, %xmm8, %xmm10                /* SR - SL */
    vmulsd  %xmm9, %xmm8, %xmm11                /* SR * SL */
    xorl    %r9d, %r9d
.Lhllk:
    vmovsd  V_FLV(%rbp,%r9), %xmm0
    vmulsd  %xmm8, %xmm0, %xmm0
    vmovsd  V_FRV(%rbp,%r9), %xmm1
    vmulsd  %xmm9, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  V_URV(%rbp,%r9), %xmm2
    vsubsd  V_ULV(%rbp,%r9), %xmm2, %xmm2
    vmulsd  %xmm11, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm10, %xmm0, %xmm0
    vmovsd  %xmm0, V_FR(%rbp,%r9)
    addq    $8, %r9
    cmpq    $40, %r9
    jl      .Lhllk
    jmp     .Lvisc

.Lplain:
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  V_SL(%rbp), %xmm0
    vcomisd %xmm1, %xmm0
    jae     .LcopyFL
    vmovsd  V_QSTAR(%rbp), %xmm0
    vcomisd %xmm1, %xmm0
    jae     .LstarL
    vmovsd  V_SR(%rbp), %xmm0
    vcomisd %xmm1, %xmm0
    jae     .LstarR
    jmp     .LcopyFR

.LstarL:
    vmovsd  V_SL(%rbp), %xmm0
    vsubsd  V_QSTAR(%rbp), %xmm0, %xmm7         /* D_L */
    vmovsd  V_NL(%rbp), %xmm1
    vmovsd  V_VL(%rbp), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vdivsd  %xmm7, %xmm2, %xmm3                 /* rhoL NL / DL */
    vmovsd  %xmm3, V_UST(%rbp)
    vmulsd  V_QSTAR(%rbp), %xmm3, %xmm4
    vmovsd  %xmm4, V_UST+8(%rbp)
    vmulsd  V_VL+16(%rbp), %xmm3, %xmm4
    vmovsd  %xmm4, V_UST+16(%rbp)
    vmulsd  V_VL+24(%rbp), %xmm3, %xmm4
    vmovsd  %xmm4, V_UST+24(%rbp)
    vmovsd  V_EL(%rbp), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  V_PSTAR(%rbp), %xmm5
    vmulsd  V_QSTAR(%rbp), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  V_VL+32(%rbp), %xmm5
    vmulsd  V_VL+8(%rbp), %xmm5, %xmm5
    vsubsd  %xmm5, %xmm4, %xmm4
    vdivsd  %xmm7, %xmm4, %xmm4
    vmovsd  %xmm4, V_UST+32(%rbp)
    vmovsd  V_SL(%rbp), %xmm8
    xorl    %r9d, %r9d
.LstarLk:
    vmovsd  V_UST(%rbp,%r9), %xmm0
    vsubsd  V_ULV(%rbp,%r9), %xmm0, %xmm0
    vmulsd  %xmm8, %xmm0, %xmm0
    vaddsd  V_FLV(%rbp,%r9), %xmm0, %xmm0
    vmovsd  %xmm0, V_FR(%rbp,%r9)
    addq    $8, %r9
    cmpq    $40, %r9
    jl      .LstarLk
    jmp     .Lvisc

.LstarR:
    vmovsd  V_SR(%rbp), %xmm0
    vsubsd  V_QSTAR(%rbp), %xmm0, %xmm7         /* D_R */
    vmovsd  V_NR(%rbp), %xmm1
    vmovsd  V_VR(%rbp), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vdivsd  %xmm7, %xmm2, %xmm3
    vmovsd  %xmm3, V_UST(%rbp)
    vmulsd  V_QSTAR(%rbp), %xmm3, %xmm4
    vmovsd  %xmm4, V_UST+8(%rbp)
    vmulsd  V_VR+16(%rbp), %xmm3, %xmm4
    vmovsd  %xmm4, V_UST+16(%rbp)
    vmulsd  V_VR+24(%rbp), %xmm3, %xmm4
    vmovsd  %xmm4, V_UST+24(%rbp)
    vmovsd  V_ER(%rbp), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  V_PSTAR(%rbp), %xmm5
    vmulsd  V_QSTAR(%rbp), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  V_VR+32(%rbp), %xmm5
    vmulsd  V_VR+8(%rbp), %xmm5, %xmm5
    vsubsd  %xmm5, %xmm4, %xmm4
    vdivsd  %xmm7, %xmm4, %xmm4
    vmovsd  %xmm4, V_UST+32(%rbp)
    vmovsd  V_SR(%rbp), %xmm8
    xorl    %r9d, %r9d
.LstarRk:
    vmovsd  V_UST(%rbp,%r9), %xmm0
    vsubsd  V_URV(%rbp,%r9), %xmm0, %xmm0
    vmulsd  %xmm8, %xmm0, %xmm0
    vaddsd  V_FRV(%rbp,%r9), %xmm0, %xmm0
    vmovsd  %xmm0, V_FR(%rbp,%r9)
    addq    $8, %r9
    cmpq    $40, %r9
    jl      .LstarRk
    jmp     .Lvisc

.LcopyFL:
    xorl    %r9d, %r9d
.LcFLk:
    vmovsd  V_FLV(%rbp,%r9), %xmm0
    vmovsd  %xmm0, V_FR(%rbp,%r9)
    addq    $8, %r9
    cmpq    $40, %r9
    jl      .LcFLk
    jmp     .Lvisc

.LcopyFR:
    xorl    %r9d, %r9d
.LcFRk:
    vmovsd  V_FRV(%rbp,%r9), %xmm0
    vmovsd  %xmm0, V_FR(%rbp,%r9)
    addq    $8, %r9
    cmpq    $40, %r9
    jl      .LcFRk
    jmp     .Lvisc

.Lzero:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, V_FR(%rbp)
    vmovsd  %xmm0, V_FR+8(%rbp)
    vmovsd  %xmm0, V_FR+16(%rbp)
    vmovsd  %xmm0, V_FR+24(%rbp)
    vmovsd  %xmm0, V_FR+32(%rbp)

/* ---------------- artificial viscosity + store ---------------------- */
.Lvisc:
    vmovsd  -48(%r14), %xmm0                    /* u_A */
    vsubsd    8(%r14), %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vmaxsd  %xmm1, %xmm0, %xmm0
    vmulsd  V_CVISC(%rbp), %xmm0, %xmm15        /* nu */

    movq    V_FLUX(%rbp), %rax
    movq    %r15, %rcx
    imulq   $40, %rcx, %rcx
    addq    %rcx, %rax                          /* &flux[5f] */
    leaq    -56(%r14), %rdx                     /* &cell A */

    vmovsd  (%rdx), %xmm8                       /* rho_A */
    vmovsd  (%r14), %xmm9                       /* rho_B */

    vsubsd  %xmm9, %xmm8, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vaddsd  V_FR(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)

    vmovsd  8(%rdx), %xmm1
    vmulsd  %xmm8, %xmm1, %xmm1
    vmovsd  8(%r14), %xmm2
    vmulsd  %xmm9, %xmm2, %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1
    vaddsd  V_FR+8(%rbp), %xmm1, %xmm1
    vmovsd  %xmm1, 8(%rax)

    vmovsd  16(%rdx), %xmm1
    vmulsd  %xmm8, %xmm1, %xmm1
    vmovsd  16(%r14), %xmm2
    vmulsd  %xmm9, %xmm2, %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1
    vaddsd  V_FR+16(%rbp), %xmm1, %xmm1
    vmovsd  %xmm1, 16(%rax)

    vmovsd  24(%rdx), %xmm1
    vmulsd  %xmm8, %xmm1, %xmm1
    vmovsd  24(%r14), %xmm2
    vmulsd  %xmm9, %xmm2, %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1
    vaddsd  V_FR+24(%rbp), %xmm1, %xmm1
    vmovsd  %xmm1, 24(%rax)

    /* E^v_A */
    vmovsd  8(%rdx), %xmm0
    vmulsd  %xmm0, %xmm0, %xmm0
    vmovsd  16(%rdx), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  24(%rdx), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm8, %xmm0, %xmm0
    vmulsd  .LC05(%rip), %xmm0, %xmm0
    vaddsd  48(%rdx), %xmm0, %xmm0
    /* E^v_B */
    vmovsd  8(%r14), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vmovsd  16(%r14), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  24(%r14), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmulsd  %xmm9, %xmm2, %xmm2
    vmulsd  .LC05(%rip), %xmm2, %xmm2
    vaddsd  48(%r14), %xmm2, %xmm2
    vsubsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vaddsd  V_FR+32(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, 32(%rax)

/* ---------------------- advance the loop --------------------------- */
.Lnoface:
    vmovsd  V_QP(%rbp), %xmm0
    vmovsd  %xmm0, V_QPPREV(%rbp)
    vmovsd  V_QP+8(%rbp), %xmm0
    vmovsd  %xmm0, V_QPPREV+8(%rbp)
    vmovsd  V_QP+16(%rbp), %xmm0
    vmovsd  %xmm0, V_QPPREV+16(%rbp)
    vmovsd  V_QP+24(%rbp), %xmm0
    vmovsd  %xmm0, V_QPPREV+24(%rbp)
    vmovsd  V_QP+32(%rbp), %xmm0
    vmovsd  %xmm0, V_QPPREV+32(%rbp)
    vmovsd  V_QP+40(%rbp), %xmm0
    vmovsd  %xmm0, V_QPPREV+40(%rbp)
    vmovsd  V_QP+48(%rbp), %xmm0
    vmovsd  %xmm0, V_QPPREV+48(%rbp)

    incq    %r15
    addq    $56, %r14
    addq    $56, %rbx
    cmpq    %r13, %r15
    jg      .Ldone

    vmovsd  V_F1(%rbp), %xmm0
    vmovsd  %xmm0, V_F0(%rbp)
    vmovsd  V_F2(%rbp), %xmm0
    vmovsd  %xmm0, V_F1(%rbp)
    FTILDE
    vmovsd  %xmm0, V_F2(%rbp)
    jmp     .Lloop

.Ldone:
    vzeroupper
    addq    $1032, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   spark_faceflux, .-spark_faceflux

/* -------------------------- constants ------------------------------ */
    .section .rodata
    .align  16
.LCabs:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
    .align  8
.LC1:       .quad 0x3ff0000000000000      /* 1.0       */
.LC05:      .quad 0x3fe0000000000000      /* 0.5       */
.LC025:     .quad 0x3fd0000000000000      /* 0.25      */
.LC2:       .quad 0x4000000000000000      /* 2.0       */
.LC3:       .quad 0x4008000000000000      /* 3.0       */
.LC4:       .quad 0x4010000000000000      /* 4.0       */
.LC10:      .quad 0x4024000000000000      /* 10.0      */
.LC085:     .quad 0x3feb333333333333      /* 0.85      */
.LC075:     .quad 0x3fe8000000000000      /* 0.75      */
.LC01:      .quad 0x3fb999999999999a      /* 0.1       */
.LC03:      .quad 0x3fd3333333333333      /* 0.3       */
.LC06:      .quad 0x3fe3333333333333      /* 0.6       */
.LC1_3:     .quad 0x3fd5555555555555      /* 1/3       */
.LC1_6:     .quad 0x3fc5555555555555      /* 1/6       */
.LC5_6:     .quad 0x3feaaaaaaaaaaaab      /* 5/6       */
.LC7_6:     .quad 0x3ff2aaaaaaaaaaab      /* 7/6       */
.LC11_6:    .quad 0x3ffd555555555555      /* 11/6      */
.LC13_12:   .quad 0x3ff1555555555555      /* 13/12     */
.LC1em36:   .double 1e-36
.LCeta:     .double 1e-99
    .section .note.GNU-stack,"",@progbits
