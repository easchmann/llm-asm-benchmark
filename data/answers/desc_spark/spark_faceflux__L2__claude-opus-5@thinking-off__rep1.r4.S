    .text
    .globl spark_faceflux
    .type   spark_faceflux, @function

/* =====================================================================
   void spark_faceflux(long n, const double *q, const long *shock,
                       long hybrid, double tiny, double smalldens,
                       double smallpres, double cvisc, double *flux)

   SysV AMD64:
     rdi=n, rsi=q, rdx=shock, rcx=hybrid, r8=flux
     xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc
   ===================================================================== */

    .set S_n,     -48
    .set S_q,     -56
    .set S_shock, -64
    .set S_hyb,   -72
    .set S_flux,  -80
    .set S_tiny,  -88
    .set S_sdens, -96
    .set S_spres, -104
    .set S_cvisc, -112
    .set S_C,     -120
    .set S_fC,    -128
    .set S_H,     -136
    .set S_SL,    -144
    .set S_SR,    -152
    .set S_NL,    -160
    .set S_NR,    -168
    .set S_qst,   -176
    .set S_pst,   -184
    .set S_r1,    -192
    .set S_r2,    -200
    .set S_r3,    -208
    .set S_P1,    -216
    .set S_P2,    -224
    .set S_P3,    -232
    .set S_M1,    -240
    .set S_M2,    -248
    .set S_M3,    -256
    .set S_nu,    -264
    .set S_q0,    -272
    .set S_flat,  -304           /* 3 doubles: -304,-296,-288 */
    .set S_Qp,    -368           /* 7 doubles */
    .set S_Qm,    -432           /* 7 doubles */
    .set S_QpA,   -496           /* 7 doubles */
    .set S_VL,    -560           /* 7 doubles */
    .set S_VR,    -624           /* 7 doubles */
    .set S_UL,    -688           /* 5 doubles */
    .set S_UR,    -752           /* 5 doubles */
    .set S_FL,    -816           /* 5 doubles */
    .set S_FRr,   -880           /* 5 doubles */
    .set S_UsL,   -944           /* 5 doubles */
    .set S_UsR,   -1008          /* 5 doubles */
    .set S_Fres,  -1072          /* 5 doubles */

/* ---- build U[] at ub and F[] at fb from primitive state at \st ---- */
.macro MAKE_UF st, ub, fb
    movsd   0(\st), %xmm0            /* rho */
    movsd   8(\st), %xmm1            /* u   */
    movsd   16(\st), %xmm2           /* v   */
    movsd   24(\st), %xmm3           /* w   */
    movsd   32(\st), %xmm4           /* p   */
    movapd  %xmm1, %xmm5
    mulsd   %xmm5, %xmm5
    movapd  %xmm2, %xmm6
    mulsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    movapd  %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    mulsd   %xmm0, %xmm5
    mulsd   .LChalf(%rip), %xmm5
    addsd   48(\st), %xmm5           /* E = 1/2 rho |u|^2 + eps */
    movapd  %xmm0, %xmm7
    mulsd   %xmm1, %xmm7             /* rho u */
    movsd   %xmm0, \ub+0(%rbp)
    movsd   %xmm7, \ub+8(%rbp)
    movapd  %xmm0, %xmm6
    mulsd   %xmm2, %xmm6
    movsd   %xmm6, \ub+16(%rbp)
    movapd  %xmm0, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm6, \ub+24(%rbp)
    movsd   %xmm5, \ub+32(%rbp)
    movsd   %xmm7, \fb+0(%rbp)
    movapd  %xmm7, %xmm6
    mulsd   %xmm1, %xmm6
    addsd   %xmm4, %xmm6
    movsd   %xmm6, \fb+8(%rbp)
    movapd  %xmm7, %xmm6
    mulsd   %xmm2, %xmm6
    movsd   %xmm6, \fb+16(%rbp)
    movapd  %xmm7, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm6, \fb+24(%rbp)
    movapd  %xmm5, %xmm6
    addsd   %xmm4, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, \fb+32(%rbp)
.endm

/* ---- build Ustar[] at usb from state \st, base U at ub, S=sv, N=nv ---- */
.macro MAKE_US st, usb, ub, sv, nv
    movsd   S_qst(%rbp), %xmm10      /* q*  */
    movsd   S_pst(%rbp), %xmm11      /* p*  */
    movsd   \sv(%rbp), %xmm8         /* S   */
    movsd   \nv(%rbp), %xmm9         /* N   */
    movapd  %xmm8, %xmm12
    subsd   %xmm10, %xmm12           /* D = S - q* */
    movsd   0(\st), %xmm0
    mulsd   %xmm9, %xmm0
    divsd   %xmm12, %xmm0            /* rho N / D */
    movsd   %xmm0, \usb+0(%rbp)
    movapd  %xmm0, %xmm1
    mulsd   %xmm10, %xmm1
    movsd   %xmm1, \usb+8(%rbp)
    movsd   0(\st), %xmm1
    mulsd   16(\st), %xmm1
    mulsd   %xmm9, %xmm1
    divsd   %xmm12, %xmm1
    movsd   %xmm1, \usb+16(%rbp)
    movsd   0(\st), %xmm1
    mulsd   24(\st), %xmm1
    mulsd   %xmm9, %xmm1
    divsd   %xmm12, %xmm1
    movsd   %xmm1, \usb+24(%rbp)
    movsd   \ub+32(%rbp), %xmm2      /* E */
    mulsd   %xmm9, %xmm2             /* E N */
    movapd  %xmm11, %xmm3
    mulsd   %xmm10, %xmm3            /* p* q* */
    addsd   %xmm3, %xmm2
    movsd   32(\st), %xmm3           /* p */
    mulsd   8(\st), %xmm3            /* p u */
    subsd   %xmm3, %xmm2
    divsd   %xmm12, %xmm2
    movsd   %xmm2, \usb+32(%rbp)
.endm

spark_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $1232, %rsp

    movq    %rdi, S_n(%rbp)
    movq    %rsi, S_q(%rbp)
    movq    %rdx, S_shock(%rbp)
    movq    %rcx, S_hyb(%rbp)
    movq    %r8, S_flux(%rbp)
    movsd   %xmm0, S_tiny(%rbp)
    movsd   %xmm1, S_sdens(%rbp)
    movsd   %xmm2, S_spres(%rbp)
    movsd   %xmm3, S_cvisc(%rbp)

    movq    $-1, S_C(%rbp)

/* ===================== loop over cells C = -1 .. n =================== */
.Lcell_loop:
    movq    S_C(%rbp), %rax
    cmpq    S_n(%rbp), %rax
    jg      .Ldone

/* --------- flattening: f~_j for j = C-1, C, C+1 --------- */
    xorq    %r12, %r12
.Lflat_loop:
    movq    S_C(%rbp), %r13
    decq    %r13
    addq    %r12, %r13               /* j = C-1+r */
    addq    $4, %r13
    imulq   $56, %r13, %r13
    addq    S_q(%rbp), %r13          /* &q[cell j] */

    /* dp = |p_{j+1} - p_{j-1}| */
    movsd   88(%r13), %xmm4          /* p_{j+1} = 56+32 */
    subsd   -24(%r13), %xmm4         /* p_{j-1} = -56+32 */
    andpd   .LCabs(%rip), %xmm4
    /* den = max(eta, |p_{j+2} - p_{j-2}|) */
    movsd   144(%r13), %xmm6         /* p_{j+2} = 112+32 */
    subsd   -80(%r13), %xmm6         /* p_{j-2} = -112+32 */
    andpd   .LCabs(%rip), %xmm6
    movsd   .LCeta(%rip), %xmm7
    maxsd   %xmm7, %xmm6
    movapd  %xmm4, %xmm0
    divsd   %xmm6, %xmm0             /* b */

    /* Z = dp / (gamma_j * p_j) */
    movsd   32(%r13), %xmm1          /* p_j */
    mulsd   40(%r13), %xmm1          /* * gamma_j */
    movapd  %xmm4, %xmm2
    divsd   %xmm1, %xmm2             /* Z */

    movsd   .LCone(%rip), %xmm6      /* 1.0 */
    xorpd   %xmm7, %xmm7             /* 0.0 */

    /* a = max(0, min(1, (0.85 - b)/0.10)) */
    movsd   .LC085(%rip), %xmm3
    subsd   %xmm0, %xmm3
    divsd   .LC010(%rip), %xmm3
    minsd   %xmm6, %xmm3
    maxsd   %xmm7, %xmm3             /* a */

    /* ft = max(a, min(1, (0.75 - Z)/0.50)) */
    movsd   .LC075(%rip), %xmm5
    subsd   %xmm2, %xmm5
    divsd   .LC050(%rip), %xmm5
    minsd   %xmm6, %xmm5
    maxsd   %xmm3, %xmm5

    /* if NOT (u_{j+1} < u_{j-1}) then ft = 1 */
    movsd   -48(%r13), %xmm1         /* u_{j-1} = -56+8 */
    movsd   64(%r13), %xmm2          /* u_{j+1} = 56+8 */
    comisd  %xmm2, %xmm1             /* u_{j-1} ? u_{j+1} */
    ja      .Lflat_store             /* u_{j-1} > u_{j+1} : keep ft */
    movapd  %xmm6, %xmm5             /* else 1.0 */
.Lflat_store:
    movsd   %xmm5, S_flat(%rbp,%r12,8)
    incq    %r12
    cmpq    $3, %r12
    jl      .Lflat_loop

    movsd   S_flat+0(%rbp), %xmm0
    minsd   S_flat+8(%rbp), %xmm0
    minsd   S_flat+16(%rbp), %xmm0
    movsd   %xmm0, S_fC(%rbp)

/* --------- WENO reconstruction for the 7 variables --------- */
    movq    S_C(%rbp), %r13
    addq    $4, %r13
    imulq   $56, %r13, %r13
    addq    S_q(%rbp), %r13          /* &q[cell C] */

    xorq    %r12, %r12
.Lvar_loop:
    movsd   -112(%r13,%r12,8), %xmm8     /* q_{-2} */
    movsd   -56(%r13,%r12,8), %xmm9      /* q_{-1} */
    movsd   0(%r13,%r12,8), %xmm10       /* q_0    */
    movsd   56(%r13,%r12,8), %xmm11      /* q_{+1} */
    movsd   112(%r13,%r12,8), %xmm12     /* q_{+2} */
    movsd   %xmm10, S_q0(%rbp)

    /* beta1 = 13/12 (qm2 - 2 qm1 + q0)^2 + 1/4 (qm2 - 4 qm1 + 3 q0)^2 */
    movapd  %xmm9, %xmm0
    addsd   %xmm0, %xmm0
    movapd  %xmm8, %xmm1
    subsd   %xmm0, %xmm1
    addsd   %xmm10, %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   .LC1312(%rip), %xmm1
    movapd  %xmm9, %xmm2
    mulsd   .LC4(%rip), %xmm2
    movapd  %xmm8, %xmm3
    subsd   %xmm2, %xmm3
    movapd  %xmm10, %xmm2
    mulsd   .LC3(%rip), %xmm2
    addsd   %xmm2, %xmm3
    mulsd   %xmm3, %xmm3
    mulsd   .LCqtr(%rip), %xmm3
    addsd   %xmm3, %xmm1
    movapd  %xmm1, %xmm13            /* beta1 */

    /* beta2 = 13/12 (qm1 - 2 q0 + q1)^2 + 1/4 (qm1 - q1)^2 */
    movapd  %xmm10, %xmm0
    addsd   %xmm0, %xmm0
    movapd  %xmm9, %xmm1
    subsd   %xmm0, %xmm1
    addsd   %xmm11, %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   .LC1312(%rip), %xmm1
    movapd  %xmm9, %xmm3
    subsd   %xmm11, %xmm3
    mulsd   %xmm3, %xmm3
    mulsd   .LCqtr(%rip), %xmm3
    addsd   %xmm3, %xmm1
    movapd  %xmm1, %xmm14            /* beta2 */

    /* beta3 = 13/12 (q0 - 2 q1 + q2)^2 + 1/4 (3 q0 - 4 q1 + q2)^2 */
    movapd  %xmm11, %xmm0
    addsd   %xmm0, %xmm0
    movapd  %xmm10, %xmm1
    subsd   %xmm0, %xmm1
    addsd   %xmm12, %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   .LC1312(%rip), %xmm1
    movapd  %xmm10, %xmm3
    mulsd   .LC3(%rip), %xmm3
    movapd  %xmm11, %xmm2
    mulsd   .LC4(%rip), %xmm2
    subsd   %xmm2, %xmm3
    addsd   %xmm12, %xmm3
    mulsd   %xmm3, %xmm3
    mulsd   .LCqtr(%rip), %xmm3
    addsd   %xmm3, %xmm1
    movapd  %xmm1, %xmm15            /* beta3 */

    /* tau5 = |beta1 - beta3|,  r_k = 1 + tau5/(beta_k + 1e-36) */
    movapd  %xmm13, %xmm0
    subsd   %xmm15, %xmm0
    andpd   .LCabs(%rip), %xmm0
    movsd   .LCe36(%rip), %xmm7
    movsd   .LCone(%rip), %xmm6

    movapd  %xmm13, %xmm1
    addsd   %xmm7, %xmm1
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    addsd   %xmm6, %xmm2
    movsd   %xmm2, S_r1(%rbp)
    movapd  %xmm14, %xmm1
    addsd   %xmm7, %xmm1
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    addsd   %xmm6, %xmm2
    movsd   %xmm2, S_r2(%rbp)
    movapd  %xmm15, %xmm1
    addsd   %xmm7, %xmm1
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    addsd   %xmm6, %xmm2
    movsd   %xmm2, S_r3(%rbp)

    /* P1 = 1/3 qm2 - 7/6 qm1 + 11/6 q0 */
    movapd  %xmm8, %xmm0
    mulsd   .LC1_3(%rip), %xmm0
    movapd  %xmm9, %xmm1
    mulsd   .LC7_6(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movapd  %xmm10, %xmm1
    mulsd   .LC11_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, S_P1(%rbp)

    /* P2 = -1/6 qm1 + 5/6 q0 + 1/3 q1 */
    movapd  %xmm10, %xmm0
    mulsd   .LC5_6(%rip), %xmm0
    movapd  %xmm9, %xmm1
    mulsd   .LC1_6(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movapd  %xmm11, %xmm1
    mulsd   .LC1_3(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, S_P2(%rbp)

    /* P3 = 1/3 q0 + 5/6 q1 - 1/6 q2 */
    movapd  %xmm10, %xmm0
    mulsd   .LC1_3(%rip), %xmm0
    movapd  %xmm11, %xmm1
    mulsd   .LC5_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm12, %xmm1
    mulsd   .LC1_6(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, S_P3(%rbp)

    /* M1 = -1/6 qm2 + 5/6 qm1 + 1/3 q0 */
    movapd  %xmm9, %xmm0
    mulsd   .LC5_6(%rip), %xmm0
    movapd  %xmm8, %xmm1
    mulsd   .LC1_6(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movapd  %xmm10, %xmm1
    mulsd   .LC1_3(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, S_M1(%rbp)

    /* M2 = 1/3 qm1 + 5/6 q0 - 1/6 q1 */
    movapd  %xmm9, %xmm0
    mulsd   .LC1_3(%rip), %xmm0
    movapd  %xmm10, %xmm1
    mulsd   .LC5_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm11, %xmm1
    mulsd   .LC1_6(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, S_M2(%rbp)

    /* M3 = 11/6 q0 - 7/6 q1 + 1/3 q2 */
    movapd  %xmm10, %xmm0
    mulsd   .LC11_6(%rip), %xmm0
    movapd  %xmm11, %xmm1
    mulsd   .LC7_6(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movapd  %xmm12, %xmm1
    mulsd   .LC1_3(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, S_M3(%rbp)

    /* plus side: g = (0.1, 0.6, 0.3) */
    movsd   S_r1(%rbp), %xmm0
    mulsd   .LC01(%rip), %xmm0
    movsd   S_r2(%rbp), %xmm1
    mulsd   .LC06(%rip), %xmm1
    movsd   S_r3(%rbp), %xmm2
    mulsd   .LC03(%rip), %xmm2
    movapd  %xmm0, %xmm3
    addsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3
    mulsd   S_P1(%rbp), %xmm0
    mulsd   S_P2(%rbp), %xmm1
    mulsd   S_P3(%rbp), %xmm2
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    divsd   %xmm3, %xmm0
    movsd   S_fC(%rbp), %xmm4
    mulsd   %xmm4, %xmm0
    movsd   .LCone(%rip), %xmm5
    subsd   %xmm4, %xmm5
    movsd   S_q0(%rbp), %xmm6
    mulsd   %xmm5, %xmm6
    addsd   %xmm6, %xmm0
    movapd  %xmm0, %xmm13            /* q+ */

    /* minus side: g = (0.3, 0.6, 0.1) */
    movsd   S_r1(%rbp), %xmm0
    mulsd   .LC03(%rip), %xmm0
    movsd   S_r2(%rbp), %xmm1
    mulsd   .LC06(%rip), %xmm1
    movsd   S_r3(%rbp), %xmm2
    mulsd   .LC01(%rip), %xmm2
    movapd  %xmm0, %xmm3
    addsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3
    mulsd   S_M1(%rbp), %xmm0
    mulsd   S_M2(%rbp), %xmm1
    mulsd   S_M3(%rbp), %xmm2
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    divsd   %xmm3, %xmm0
    movsd   S_fC(%rbp), %xmm4
    mulsd   %xmm4, %xmm0
    movsd   .LCone(%rip), %xmm5
    subsd   %xmm4, %xmm5
    movsd   S_q0(%rbp), %xmm6
    mulsd   %xmm5, %xmm6
    addsd   %xmm6, %xmm0
    movapd  %xmm0, %xmm14            /* q- */

    /* monotonicity: (q+ - q0)(q0 - q-) <= 0 -> both q0 */
    movsd   S_q0(%rbp), %xmm10
    movapd  %xmm13, %xmm0
    subsd   %xmm10, %xmm0
    movapd  %xmm10, %xmm1
    subsd   %xmm14, %xmm1
    mulsd   %xmm1, %xmm0             /* prod */
    xorpd   %xmm2, %xmm2
    comisd  %xmm2, %xmm0             /* prod ? 0 */
    ja      .Lkeep                   /* prod > 0 -> keep */
    movapd  %xmm10, %xmm13
    movapd  %xmm10, %xmm14
.Lkeep:
    movsd   %xmm13, S_Qp(%rbp,%r12,8)
    movsd   %xmm14, S_Qm(%rbp,%r12,8)

    incq    %r12
    cmpq    $7, %r12
    jl      .Lvar_loop

/* --------- face f = C, only for C >= 0 --------- */
    movq    S_C(%rbp), %rax
    testq   %rax, %rax
    js      .Lshift

    xorq    %r12, %r12
.Lcpy_loop:
    movsd   S_QpA(%rbp,%r12,8), %xmm0
    movsd   %xmm0, S_VL(%rbp,%r12,8)
    movsd   S_Qm(%rbp,%r12,8), %xmm0
    movsd   %xmm0, S_VR(%rbp,%r12,8)
    incq    %r12
    cmpq    $7, %r12
    jl      .Lcpy_loop

    /* floors */
    movsd   S_sdens(%rbp), %xmm14
    movsd   S_spres(%rbp), %xmm15
    movsd   S_VL+0(%rbp), %xmm0
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, S_VL+0(%rbp)
    movsd   S_VL+32(%rbp), %xmm0
    maxsd   %xmm15, %xmm0
    movsd   %xmm0, S_VL+32(%rbp)
    movsd   S_VR+0(%rbp), %xmm0
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, S_VR+0(%rbp)
    movsd   S_VR+32(%rbp), %xmm0
    maxsd   %xmm15, %xmm0
    movsd   %xmm0, S_VR+32(%rbp)

    /* H = shock[f] | shock[f+1] */
    movq    S_shock(%rbp), %rbx
    movq    S_C(%rbp), %rax
    movq    0(%rbx,%rax,8), %r9
    orq     8(%rbx,%rax,8), %r9
    movq    %r9, S_H(%rbp)

    /* degeneracy: (0 < x < tiny) for rho/p on either side */
    movsd   S_tiny(%rbp), %xmm7
    xorpd   %xmm6, %xmm6
    xorl    %r10d, %r10d
    movsd   S_VL+0(%rbp), %xmm0
    comisd  %xmm6, %xmm0
    jbe     101f
    comisd  %xmm7, %xmm0
    jae     101f
    movl    $1, %r10d
101:
    movsd   S_VL+32(%rbp), %xmm0
    comisd  %xmm6, %xmm0
    jbe     102f
    comisd  %xmm7, %xmm0
    jae     102f
    movl    $1, %r10d
102:
    movsd   S_VR+0(%rbp), %xmm0
    comisd  %xmm6, %xmm0
    jbe     103f
    comisd  %xmm7, %xmm0
    jae     103f
    movl    $1, %r10d
103:
    movsd   S_VR+32(%rbp), %xmm0
    comisd  %xmm6, %xmm0
    jbe     104f
    comisd  %xmm7, %xmm0
    jae     104f
    movl    $1, %r10d
104:
    testl   %r10d, %r10d
    jz      .Lriemann

    xorpd   %xmm0, %xmm0
    movsd   %xmm0, S_Fres+0(%rbp)
    movsd   %xmm0, S_Fres+8(%rbp)
    movsd   %xmm0, S_Fres+16(%rbp)
    movsd   %xmm0, S_Fres+24(%rbp)
    movsd   %xmm0, S_Fres+32(%rbp)
    jmp     .Lvisc

.Lriemann:
    leaq    S_VL(%rbp), %r14
    leaq    S_VR(%rbp), %r15

    movsd   40(%r14), %xmm0          /* gammaL */
    mulsd   32(%r14), %xmm0          /* * pL */
    divsd   0(%r14), %xmm0           /* / rhoL */
    sqrtsd  %xmm0, %xmm0             /* cL */
    movsd   40(%r15), %xmm1
    mulsd   32(%r15), %xmm1
    divsd   0(%r15), %xmm1
    sqrtsd  %xmm1, %xmm1             /* cR */

    movsd   8(%r14), %xmm2           /* uL */
    movsd   8(%r15), %xmm3           /* uR */
    movapd  %xmm2, %xmm4
    subsd   %xmm0, %xmm4
    movapd  %xmm3, %xmm5
    subsd   %xmm1, %xmm5
    minsd   %xmm5, %xmm4
    movsd   %xmm4, S_SL(%rbp)
    movapd  %xmm2, %xmm4
    addsd   %xmm0, %xmm4
    movapd  %xmm3, %xmm5
    addsd   %xmm1, %xmm5
    maxsd   %xmm5, %xmm4
    movsd   %xmm4, S_SR(%rbp)

    MAKE_UF %r14, S_UL, S_FL
    MAKE_UF %r15, S_UR, S_FRr

    movsd   S_SL(%rbp), %xmm4
    subsd   8(%r14), %xmm4
    movsd   %xmm4, S_NL(%rbp)        /* NL = SL - uL */
    movsd   S_SR(%rbp), %xmm5
    subsd   8(%r15), %xmm5
    movsd   %xmm5, S_NR(%rbp)        /* NR = SR - uR */

    /* q* = (rhoR uR NR - rhoL uL NL + pL - pR) / (rhoR NR - rhoL NL) */
    movapd  %xmm5, %xmm0
    mulsd   0(%r15), %xmm0           /* rhoR NR */
    movapd  %xmm0, %xmm2
    mulsd   8(%r15), %xmm0           /* rhoR NR uR */
    movapd  %xmm4, %xmm1
    mulsd   0(%r14), %xmm1           /* rhoL NL */
    movapd  %xmm1, %xmm3
    mulsd   8(%r14), %xmm1           /* rhoL NL uL */
    subsd   %xmm1, %xmm0
    addsd   32(%r14), %xmm0
    subsd   32(%r15), %xmm0
    subsd   %xmm3, %xmm2             /* rhoR NR - rhoL NL */
    divsd   %xmm2, %xmm0
    movsd   %xmm0, S_qst(%rbp)

    /* p* = rhoL NL (q* - uL) + pL */
    movsd   S_NL(%rbp), %xmm1
    mulsd   0(%r14), %xmm1
    movapd  %xmm0, %xmm2
    subsd   8(%r14), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   32(%r14), %xmm1
    movsd   %xmm1, S_pst(%rbp)

    MAKE_US %r14, S_UsL, S_UL, S_SL, S_NL
    MAKE_US %r15, S_UsR, S_UR, S_SR, S_NR

    movq    S_hyb(%rbp), %rax
    testq   %rax, %rax
    jz      .Lhllc
    movq    S_H(%rbp), %rax
    testq   %rax, %rax
    jz      .Lhllc

    /* ---- HLL (hybrid at shock) ---- */
    xorpd   %xmm6, %xmm6
    movsd   S_SL(%rbp), %xmm0
    comisd  %xmm6, %xmm0
    ja      .Luse_FL                 /* SL > 0 */
    movsd   S_SR(%rbp), %xmm1
    comisd  %xmm6, %xmm1
    jb      .Luse_FR                 /* SR < 0 */
    movsd   S_SR(%rbp), %xmm10
    movsd   S_SL(%rbp), %xmm11
    movapd  %xmm10, %xmm12
    subsd   %xmm11, %xmm12           /* SR - SL */
    movapd  %xmm10, %xmm13
    mulsd   %xmm11, %xmm13           /* SR SL */
    xorq    %r12, %r12
.Lhll_loop:
    movsd   S_FL(%rbp,%r12,8), %xmm0
    mulsd   %xmm10, %xmm0
    movsd   S_FRr(%rbp,%r12,8), %xmm1
    mulsd   %xmm11, %xmm1
    subsd   %xmm1, %xmm0
    movsd   S_UR(%rbp,%r12,8), %xmm2
    subsd   S_UL(%rbp,%r12,8), %xmm2
    mulsd   %xmm13, %xmm2
    addsd   %xmm2, %xmm0
    divsd   %xmm12, %xmm0
    movsd   %xmm0, S_Fres(%rbp,%r12,8)
    incq    %r12
    cmpq    $5, %r12
    jl      .Lhll_loop
    jmp     .Lvisc

    /* ---- HLLC ---- */
.Lhllc:
    xorpd   %xmm6, %xmm6
    movsd   S_SL(%rbp), %xmm0
    comisd  %xmm6, %xmm0
    jae     .Luse_FL                 /* SL >= 0 */
    movsd   S_qst(%rbp), %xmm1
    comisd  %xmm6, %xmm1
    jb      .Lhllc_right             /* q* < 0 */
    movsd   S_SL(%rbp), %xmm10
    leaq    S_FL(%rbp), %r9
    leaq    S_UsL(%rbp), %r11
    leaq    S_UL(%rbp), %rbx
    jmp     .Lcomb
.Lhllc_right:
    movsd   S_SR(%rbp), %xmm1
    comisd  %xmm6, %xmm1
    jb      .Luse_FR                 /* SR < 0 */
    movsd   S_SR(%rbp), %xmm10
    leaq    S_FRr(%rbp), %r9
    leaq    S_UsR(%rbp), %r11
    leaq    S_UR(%rbp), %rbx
.Lcomb:
    xorq    %r12, %r12
.Lcomb_loop:
    movsd   0(%r11,%r12,8), %xmm0
    subsd   0(%rbx,%r12,8), %xmm0
    mulsd   %xmm10, %xmm0
    addsd   0(%r9,%r12,8), %xmm0
    movsd   %xmm0, S_Fres(%rbp,%r12,8)
    incq    %r12
    cmpq    $5, %r12
    jl      .Lcomb_loop
    jmp     .Lvisc

.Luse_FL:
    leaq    S_FL(%rbp), %r9
    jmp     .Lcopy5
.Luse_FR:
    leaq    S_FRr(%rbp), %r9
.Lcopy5:
    xorq    %r12, %r12
.Lcopy5_loop:
    movsd   0(%r9,%r12,8), %xmm0
    movsd   %xmm0, S_Fres(%rbp,%r12,8)
    incq    %r12
    cmpq    $5, %r12
    jl      .Lcopy5_loop

/* --------- artificial viscosity and store --------- */
.Lvisc:
    movq    S_C(%rbp), %rax
    addq    $4, %rax
    imulq   $56, %rax, %rax
    addq    S_q(%rbp), %rax
    movq    %rax, %r15               /* cell B = C */
    leaq    -56(%rax), %r14          /* cell A = C-1 */

    movsd   8(%r14), %xmm0           /* uA */
    subsd   8(%r15), %xmm0           /* uA - uB */
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    mulsd   S_cvisc(%rbp), %xmm0
    movsd   %xmm0, S_nu(%rbp)        /* nu */

    movsd   0(%r14), %xmm2           /* rhoA */
    movsd   0(%r15), %xmm3           /* rhoB */

    /* dW0 = rhoA - rhoB */
    movapd  %xmm2, %xmm4
    subsd   %xmm3, %xmm4
    /* dW1 = rhoA uA - rhoB uB */
    movapd  %xmm2, %xmm5
    mulsd   8(%r14), %xmm5
    movapd  %xmm3, %xmm6
    mulsd   8(%r15), %xmm6
    subsd   %xmm6, %xmm5
    /* dW4 = EA - EB */
    movsd   8(%r14), %xmm7
    mulsd   %xmm7, %xmm7
    movsd   16(%r14), %xmm8
    mulsd   %xmm8, %xmm8
    addsd   %xmm8, %xmm7
    movsd   24(%r14), %xmm8
    mulsd   %xmm8, %xmm8
    addsd   %xmm8, %xmm7
    mulsd   %xmm2, %xmm7
    mulsd   .LChalf(%rip), %xmm7
    addsd   48(%r14), %xmm7          /* EA */
    movsd   8(%r15), %xmm9
    mulsd   %xmm9, %xmm9
    movsd   16(%r15), %xmm10
    mulsd   %xmm10, %xmm10
    addsd   %xmm10, %xmm9
    movsd   24(%r15), %xmm10
    mulsd   %xmm10, %xmm10
    addsd   %xmm10, %xmm9
    mulsd   %xmm3, %xmm9
    mulsd   .LChalf(%rip), %xmm9
    addsd   48(%r15), %xmm9          /* EB */
    subsd   %xmm9, %xmm7             /* dW4 */

    movsd   S_nu(%rbp), %xmm11

    movq    S_flux(%rbp), %rbx
    movq    S_C(%rbp), %rax
    imulq   $40, %rax, %rax
    addq    %rax, %rbx

    movapd  %xmm4, %xmm0
    mulsd   %xmm11, %xmm0
    addsd   S_Fres+0(%rbp), %xmm0
    movsd   %xmm0, 0(%rbx)
    movapd  %xmm5, %xmm0
    mulsd   %xmm11, %xmm0
    addsd   S_Fres+8(%rbp), %xmm0
    movsd   %xmm0, 8(%rbx)
    movsd   S_Fres+16(%rbp), %xmm0
    movsd   %xmm0, 16(%rbx)
    movsd   S_Fres+24(%rbp), %xmm0
    movsd   %xmm0, 24(%rbx)
    movapd  %xmm7, %xmm0
    mulsd   %xmm11, %xmm0
    addsd   S_Fres+32(%rbp), %xmm0
    movsd   %xmm0, 32(%rbx)

/* --------- shift Qp into QpA, next cell --------- */
.Lshift:
    xorq    %r12, %r12
.Lshift_loop:
    movsd   S_Qp(%rbp,%r12,8), %xmm0
    movsd   %xmm0, S_QpA(%rbp,%r12,8)
    incq    %r12
    cmpq    $7, %r12
    jl      .Lshift_loop

    incq    S_C(%rbp)
    jmp     .Lcell_loop

.Ldone:
    leaq    -40(%rbp), %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   spark_faceflux, .-spark_faceflux

    .section .rodata
    .align 16
.LCabs:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
    .align 8
.LCeta:   .double 1e-99
.LCe36:   .double 1e-36
.LCone:   .double 1.0
.LChalf:  .double 0.5
.LCqtr:   .double 0.25
.LC3:     .double 3.0
.LC4:     .double 4.0
/* 13/12 */
.LC1312:  .quad   0x3FF1555555555555
.LC085:   .double 0.85
.LC075:   .double 0.75
.LC010:   .double 0.10
.LC050:   .double 0.50
.LC01:    .double 0.1
.LC03:    .double 0.3
.LC06:    .double 0.6
/* 1/3 */
.LC1_3:   .quad   0x3FD5555555555555
/* 1/6 */
.LC1_6:   .quad   0x3FC5555555555555
/* 5/6 */
.LC5_6:   .quad   0x3FEAAAAAAAAAAAAB
/* 7/6 */
.LC7_6:   .quad   0x3FF2AAAAAAAAAAAB
/* 11/6 */
.LC11_6:  .quad   0x3FFD555555555555

    .section .note.GNU-stack,"",@progbits
