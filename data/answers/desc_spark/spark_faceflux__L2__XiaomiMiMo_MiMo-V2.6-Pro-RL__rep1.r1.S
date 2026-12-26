/*
 * spark_faceflux
 *
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                     double tiny, double smalldens, double smallpres,
 *                     double cvisc, double *flux);
 *
 * GNU assembler, AT&T syntax, x86-64 SysV ABI, SSE2 only.
 *
 * q[7*(i+4)+v] = value v of cell i, i = -4 .. n+3
 * shock[i+1]   = shock flag of cell i, i = -1 .. n
 * flux[5*f+v]  = flux component v of face f, f = 0 .. n
 */

    .text
    .globl  spark_faceflux
    .type   spark_faceflux, @function

/* ------------------------------------------------------------------ */
/* Local stack frame layout (offsets from %rsp)                        */
/* ------------------------------------------------------------------ */
    .equ OFF_N,        0
    .equ OFF_HYB,      8
    .equ OFF_BASEA,   16
    .equ OFF_BASEB,   24
    .equ OFF_FC,      32

    .equ FLAT0,       40
    .equ FLAT1,       48
    .equ FLAT2,       56
    .equ FLAT3,       64
    .equ OFF_FPA,     72
    .equ OFF_FPB,     80

    .equ SB1,         88
    .equ SB2,         96
    .equ SB3,        104
    .equ STAU,       112
    .equ SZ,         120
    .equ SSP1,       128
    .equ SSP2,       136
    .equ SSP3,       144
    .equ SSM1,       152
    .equ SSM2,       160
    .equ SSM3,       168
    .equ SQT1,       176
    .equ SQT2,       184
    .equ SQT3,       192
    .equ OFF_QP,     200
    .equ OFF_QM,     208

    .equ QPA0,       216
    .equ QPA1,       224
    .equ QPA2,       232
    .equ QPA3,       240
    .equ QPA4,       248
    .equ QPA5,       256
    .equ QPA6,       264

    .equ QMA0,       272
    .equ QMA1,       280
    .equ QMA2,       288
    .equ QMA3,       296
    .equ QMA4,       304
    .equ QMA5,       312
    .equ QMA6,       320

    .equ QPB0,       328
    .equ QPB1,       336
    .equ QPB2,       344
    .equ QPB3,       352
    .equ QPB4,       360
    .equ QPB5,       368
    .equ QPB6,       376

    .equ QMB0,       384
    .equ QMB1,       392
    .equ QMB2,       400
    .equ QMB3,       408
    .equ QMB4,       416
    .equ QMB5,       424
    .equ QMB6,       432

    .equ UL0,        440
    .equ UL1,        448
    .equ UL2,        456
    .equ UL3,        464
    .equ UL4,        472

    .equ UR0,        480
    .equ UR1,        488
    .equ UR2,        496
    .equ UR3,        504
    .equ UR4,        512

    .equ FL0,        520
    .equ FL1,        528
    .equ FL2,        536
    .equ FL3,        544
    .equ FL4,        552

    .equ FR0,        560
    .equ FR1,        568
    .equ FR2,        576
    .equ FR3,        584
    .equ FR4,        592

    .equ USL0,       600
    .equ USL1,       608
    .equ USL2,       616
    .equ USL3,       624
    .equ USL4,       632

    .equ USR0,       640
    .equ USR1,       648
    .equ USR2,       656
    .equ USR3,       664
    .equ USR4,       672

    .equ BL0,        680
    .equ BL1,        688
    .equ BL2,        696
    .equ BL3,        704
    .equ BL4,        712

    .equ BR0,        720
    .equ BR1,        728
    .equ BR2,        736
    .equ BR3,        744
    .equ BR4,        752

    .equ OUT0,       760
    .equ OUT1,       768
    .equ OUT2,       776
    .equ OUT3,       784
    .equ OUT4,       792

    .equ WA0,        800
    .equ WA1,        808
    .equ WA2,        816
    .equ WA3,        824
    .equ WA4,        832

    .equ WB0,        840
    .equ WB1,        848
    .equ WB2,        856
    .equ WB3,        864
    .equ WB4,        872

    .equ OFF_NU,     880
    .equ OFF_SL,     888
    .equ OFF_SR,     896
    .equ OFF_QSTAR,  904
    .equ OFF_PSTAR,  912
    .equ OFF_CL,     920
    .equ OFF_CR,     928
    .equ OFF_EL,     936
    .equ OFF_ER,     944
    .equ OFF_NL,     952
    .equ OFF_NR,     960
    .equ OFF_DL,     968
    .equ OFF_DR,     976
    .equ OFF_DEN,    984
    .equ OFF_H,      992
    .equ OFF_DEG,    1000

    .equ OFF_TINY,  1008
    .equ OFF_SMD,   1016
    .equ OFF_SMP,   1024
    .equ OFF_CV,    1032

    .equ LOCALS,    1056


/* ------------------------------------------------------------------ */
/* dst[i] = fr[i] + scl*(us[i] - uu[i])                                */
/* ------------------------------------------------------------------ */
    .macro ACCFLUX dst, fr, us, uu, scl
    movsd   \us+0(%rsp), %xmm0
    subsd   \uu+0(%rsp), %xmm0
    mulsd   \scl(%rsp), %xmm0
    addsd   \fr+0(%rsp), %xmm0
    movsd   %xmm0, \dst+0(%rsp)
    movsd   \us+8(%rsp), %xmm0
    subsd   \uu+8(%rsp), %xmm0
    mulsd   \scl(%rsp), %xmm0
    addsd   \fr+8(%rsp), %xmm0
    movsd   %xmm0, \dst+8(%rsp)
    movsd   \us+16(%rsp), %xmm0
    subsd   \uu+16(%rsp), %xmm0
    mulsd   \scl(%rsp), %xmm0
    addsd   \fr+16(%rsp), %xmm0
    movsd   %xmm0, \dst+16(%rsp)
    movsd   \us+24(%rsp), %xmm0
    subsd   \uu+24(%rsp), %xmm0
    mulsd   \scl(%rsp), %xmm0
    addsd   \fr+24(%rsp), %xmm0
    movsd   %xmm0, \dst+24(%rsp)
    movsd   \us+32(%rsp), %xmm0
    subsd   \uu+32(%rsp), %xmm0
    mulsd   \scl(%rsp), %xmm0
    addsd   \fr+32(%rsp), %xmm0
    movsd   %xmm0, \dst+32(%rsp)
    .endm

/* ------------------------------------------------------------------ */
/* dst[i] = src[i]                                                      */
/* ------------------------------------------------------------------ */
    .macro CPY5 dst, src
    movsd   \src+0(%rsp), %xmm0
    movsd   %xmm0, \dst+0(%rsp)
    movsd   \src+8(%rsp), %xmm0
    movsd   %xmm0, \dst+8(%rsp)
    movsd   \src+16(%rsp), %xmm0
    movsd   %xmm0, \dst+16(%rsp)
    movsd   \src+24(%rsp), %xmm0
    movsd   %xmm0, \dst+24(%rsp)
    movsd   \src+32(%rsp), %xmm0
    movsd   %xmm0, \dst+32(%rsp)
    .endm


spark_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $LOCALS, %rsp

    /* ---- save arguments ------------------------------------------- */
    movq    %rdi, OFF_N(%rsp)            /* n                         */
    movq    %rsi, %r13                   /* q                         */
    movq    %rdx, %r14                   /* shock                     */
    movq    %rcx, OFF_HYB(%rsp)          /* hybrid                    */
    movq    %r8,  %r15                   /* flux                      */
    movsd   %xmm0, OFF_TINY(%rsp)
    movsd   %xmm1, OFF_SMD(%rsp)
    movsd   %xmm2, OFF_SMP(%rsp)
    movsd   %xmm3, OFF_CV(%rsp)
    /* keep the four scalars in xmm12..xmm15 for the whole run         */
    movsd   %xmm0, %xmm12                /* tiny                     */
    movsd   %xmm1, %xmm13                /* smalldens                */
    movsd   %xmm2, %xmm14                /* smallpres                */
    movsd   %xmm3, %xmm15                /* cvisc                    */

    xorq    %rbx, %rbx                   /* f = 0 */

/* ================================================================== */
/*  main loop over faces f = 0 .. n                                    */
/* ================================================================== */
.Lfloop:

    /* ---- base addresses ------------------------------------------ */
    /* baseA = &q of cell f-3, baseB = &q of cell f-2                  */
    leaq    1(%rbx), %rax                /* f+1                       */
    imulq   $56, %rax, %rax              /* 56*(f+1)                  */
    leaq    (%r13,%rax), %rax
    movq    %rax, OFF_BASEA(%rsp)
    addq    $56, %rax
    movq    %rax, OFF_BASEB(%rsp)

    /* ---- flattening factors f~_j, j = f-2 .. f+1 ------------------ */
    imulq   $56, %rbx, %rax
    leaq    (%r13,%rax), %rsi            /* rsi = &q of cell f-4      */
    leaq    FLAT0(%rsp), %rdi
    movl    $4, %ecx

.Lflatloop:
    movsd   .Lc_absmask(%rip), %xmm11

    /* dp = |p_{j+1} - p_{j-1}|                                       */
    movsd   200(%rsi), %xmm0
    subsd   88(%rsi), %xmm0
    andpd   %xmm11, %xmm0

    /* |p_{j+2} - p_{j-2}|                                            */
    movsd   256(%rsi), %xmm1
    subsd   32(%rsi), %xmm1
    andpd   %xmm11, %xmm1

    /* b = dp / max(eta, |p_{j+2}-p_{j-2}|)                            */
    movsd   .Lc_eta(%rip), %xmm2
    maxsd   %xmm1, %xmm2
    movapd  %xmm0, %xmm3
    divsd   %xmm2, %xmm3                 /* b                         */

    /* Z = dp / (gamma_j * p_j)                                       */
    movsd   152(%rsi), %xmm4             /* gamma_j                   */
    mulsd   144(%rsi), %xmm4             /* * p_j                     */
    divsd   %xmm4, %xmm0                 /* Z                         */

    /* a = max(0, min(1, (0.85-b)/0.1))                                */
    movsd   .Lc_085(%rip), %xmm5
    subsd   %xmm3, %xmm5
    divsd   .Lc_01(%rip), %xmm5
    movsd   .Lc_one(%rip), %xmm6
    minsd   %xmm6, %xmm5
    xorpd   %xmm8, %xmm8
    maxsd   %xmm8, %xmm5                 /* a                         */

    /* t = min(1, (0.75-Z)/0.5)                                        */
    movsd   .Lc_075(%rip), %xmm6
    subsd   %xmm0, %xmm6
    divsd   .Lc_05(%rip), %xmm6
    movsd   .Lc_one(%rip), %xmm7
    minsd   %xmm7, %xmm6
    maxsd   %xmm6, %xmm5                 /* max(a,t)                  */

    /* if u_{j+1} < u_{j-1} use candidate, else 1                      */
    movsd   176(%rsi), %xmm6             /* u_{j+1}                   */
    movsd   64(%rsi), %xmm7              /* u_{j-1}                   */
    ucomisd %xmm7, %xmm6
    jae     .Lflat_one
    movsd   %xmm5, (%rdi)
    jmp     .Lflat_next
.Lflat_one:
    movsd   .Lc_one(%rip), %xmm5
    movsd   %xmm5, (%rdi)
.Lflat_next:
    addq    $56, %rsi
    addq    $8, %rdi
    decl    %ecx
    jnz     .Lflatloop

    /* f_A = min(f~_{f-2}, f~_{f-1}, f~_f)                             */
    movsd   FLAT0(%rsp), %xmm0
    minsd   FLAT1(%rsp), %xmm0
    minsd   FLAT2(%rsp), %xmm0
    movsd   %xmm0, OFF_FPA(%rsp)
    /* f_B = min(f~_{f-1}, f~_f, f~_{f+1})                             */
    movsd   FLAT1(%rsp), %xmm0
    minsd   FLAT2(%rsp), %xmm0
    minsd   FLAT3(%rsp), %xmm0
    movsd   %xmm0, OFF_FPB(%rsp)

/* ------------------------------------------------------------------ */
/*  WENO5 reconstruction for cells f-1 and f, variables 0..6            */
/* ------------------------------------------------------------------ */
    xorq    %r12, %r12

.Lcellloop:
    testq   %r12, %r12
    jnz     2f
    movq    OFF_BASEA(%rsp), %r9
    leaq    QPA0(%rsp), %r10
    leaq    QMA0(%rsp), %r11
    movsd   OFF_FPA(%rsp), %xmm10
    movsd   %xmm10, OFF_FC(%rsp)
    jmp     3f
2:
    movq    OFF_BASEB(%rsp), %r9
    leaq    QPB0(%rsp), %r10
    leaq    QMB0(%rsp), %r11
    movsd   OFF_FPB(%rsp), %xmm10
    movsd   %xmm10, OFF_FC(%rsp)
3:

    movl    $7, %ecx

.Lvarloop:
    /* stencil q_{-2} .. q_{+2}                                       */
    movsd    (%r9), %xmm0               /* m2                        */
    movsd   56(%r9), %xmm1              /* m1                        */
    movsd  112(%r9), %xmm2              /* z                         */
    movsd  168(%r9), %xmm3              /* p1                        */
    movsd  224(%r9), %xmm4              /* p2                        */

    /* beta1 = 13/12 (m2-2m1+z)^2 + 1/4 (m2-4m1+3z)^2                  */
    movapd  %xmm1, %xmm5
    addsd   %xmm1, %xmm5                /* 2 m1                      */
    movapd  %xmm0, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm2, %xmm6                /* t1                        */
    movapd  %xmm5, %xmm7
    addsd   %xmm5, %xmm7                /* 4 m1                      */
    movapd  %xmm2, %xmm8
    addsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8                /* 3 z                       */
    movapd  %xmm0, %xmm9
    subsd   %xmm7, %xmm9
    addsd   %xmm8, %xmm9                /* t2                        */
    movapd  %xmm6, %xmm10
    mulsd   %xmm10, %xmm10
    movsd   .Lc_13o12(%rip), %xmm11
    mulsd   %xmm10, %xmm11
    movapd  %xmm9, %xmm10
    mulsd   %xmm10, %xmm10
    mulsd   .Lc_quarter(%rip), %xmm10
    addsd   %xmm10, %xmm11
    movsd   %xmm11, SB1(%rsp)

    /* beta2 = 13/12 (m1-2z+p1)^2 + 1/4 (m1-p1)^2                      */
    movapd  %xmm2, %xmm5
    addsd   %xmm2, %xmm5                /* 2 z                       */
    movapd  %xmm1, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm3, %xmm6                /* t3                        */
    movapd  %xmm1, %xmm7
    subsd   %xmm3, %xmm7                /* t4                        */
    movapd  %xmm6, %xmm10
    mulsd   %xmm10, %xmm10
    movsd   .Lc_13o12(%rip), %xmm11
    mulsd   %xmm10, %xmm11
    movapd  %xmm7, %xmm10
    mulsd   %xmm10, %xmm10
    mulsd   .Lc_quarter(%rip), %xmm10
    addsd   %xmm10, %xmm11
    movsd   %xmm11, SB2(%rsp)

    /* beta3 = 13/12 (z-2p1+p2)^2 + 1/4 (3z-4p1+p2)^2                  */
    movapd  %xmm3, %xmm5
    addsd   %xmm3, %xmm5                /* 2 p1                      */
    movapd  %xmm2, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm4, %xmm6                /* t5                        */
    movapd  %xmm2, %xmm7
    addsd   %xmm2, %xmm7
    addsd   %xmm2, %xmm7                /* 3 z                       */
    movapd  %xmm5, %xmm8
    addsd   %xmm5, %xmm8                /* 4 p1                      */
    subsd   %xmm8, %xmm7
    addsd   %xmm4, %xmm7                /* t6                        */
    movapd  %xmm6, %xmm10
    mulsd   %xmm10, %xmm10
    movsd   .Lc_13o12(%rip), %xmm11
    mulsd   %xmm10, %xmm11
    movapd  %xmm7, %xmm10
    mulsd   %xmm10, %xmm10
    mulsd   .Lc_quarter(%rip), %xmm10
    addsd   %xmm10, %xmm11
    movsd   %xmm11, SB3(%rsp)

    /* tau5 = |beta1 - beta3|                                          */
    movsd   SB1(%rsp), %xmm10
    subsd   SB3(%rsp), %xmm10
    movsd   .Lc_absmask(%rip), %xmm11
    andpd   %xmm11, %xmm10
    movsd   %xmm10, STAU(%rsp)

    movsd   %xmm2, SZ(%rsp)             /* save q_0                   */

    /* P1 = (1/3) m2 - (7/6) m1 + (11/6) z                             */
    movapd  %xmm0, %xmm5
    mulsd   .Lc_third(%rip), %xmm5
    movapd  %xmm1, %xmm6
    mulsd   .Lc_76(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movapd  %xmm2, %xmm6
    mulsd   .Lc_116(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, SSP1(%rsp)

    /* P2 = -(1/6) m1 + (5/6) z + (1/3) p1                             */
    movapd  %xmm1, %xmm5
    mulsd   .Lc_16(%rip), %xmm5
    xorpd   %xmm6, %xmm6
    subsd   %xmm5, %xmm6
    movapd  %xmm2, %xmm5
    mulsd   .Lc_56(%rip), %xmm5
    addsd   %xmm5, %xmm6
    movapd  %xmm3, %xmm5
    mulsd   .Lc_third(%rip), %xmm5
    addsd   %xmm5, %xmm6
    movsd   %xmm6, SSP2(%rsp)

    /* P3 = (1/3) z + (5/6) p1 - (1/6) p2                              */
    movapd  %xmm2, %xmm5
    mulsd   .Lc_third(%rip), %xmm5
    movapd  %xmm3, %xmm6
    mulsd   .Lc_56(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movapd  %xmm4, %xmm6
    mulsd   .Lc_16(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm5, SSP3(%rsp)

    /* M1 = -(1/6) m2 + (5/6) m1 + (1/3) z                             */
    xorpd   %xmm5, %xmm5
    movapd  %xmm0, %xmm6
    mulsd   .Lc_16(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movapd  %xmm1, %xmm6
    mulsd   .Lc_56(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movapd  %xmm2, %xmm6
    mulsd   .Lc_third(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, SSM1(%rsp)

    /* M2 = (1/3) m1 + (5/6) z - (1/6) p1                              */
    movapd  %xmm1, %xmm5
    mulsd   .Lc_third(%rip), %xmm5
    movapd  %xmm2, %xmm6
    mulsd   .Lc_56(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movapd  %xmm3, %xmm6
    mulsd   .Lc_16(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm5, SSM2(%rsp)

    /* M3 = (11/6) z - (7/6) p1 + (1/3) p2                             */
    movapd  %xmm2, %xmm5
    mulsd   .Lc_116(%rip), %xmm5
    movapd  %xmm3, %xmm6
    mulsd   .Lc_76(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movapd  %xmm4, %xmm6
    mulsd   .Lc_third(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, SSM3(%rsp)

    /* t_k = 1 + tau5 / (beta_k + 1e-36)                               */
    movsd   STAU(%rsp), %xmm5
    movsd   SB1(%rsp), %xmm6
    addsd   .Lc_1e36(%rip), %xmm6
    divsd   %xmm6, %xmm5
    addsd   .Lc_one(%rip), %xmm5
    movsd   %xmm5, SQT1(%rsp)

    movsd   STAU(%rsp), %xmm5
    movsd   SB2(%rsp), %xmm6
    addsd   .Lc_1e36(%rip), %xmm6
    divsd   %xmm6, %xmm5
    addsd   .Lc_one(%rip), %xmm5
    movsd   %xmm5, SQT2(%rsp)

    movsd   STAU(%rsp), %xmm5
    movsd   SB3(%rsp), %xmm6
    addsd   .Lc_1e36(%rip), %xmm6
    divsd   %xmm6, %xmm5
    addsd   .Lc_one(%rip), %xmm5
    movsd   %xmm5, SQT3(%rsp)

    /* q+ with g^+ = (0.1, 0.6, 0.3)                                   */
    movsd   .Lc_pt1(%rip), %xmm5
    mulsd   SQT1(%rsp), %xmm5
    movsd   .Lc_pt6(%rip), %xmm6
    mulsd   SQT2(%rsp), %xmm6
    movsd   .Lc_pt3(%rip), %xmm7
    mulsd   SQT3(%rsp), %xmm7
    movapd  %xmm5, %xmm8
    addsd   %xmm6, %xmm8
    addsd   %xmm7, %xmm8                /* sum alpha+                 */
    divsd   %xmm8, %xmm5
    divsd   %xmm8, %xmm6
    divsd   %xmm8, %xmm7                /* omegas                     */
    movsd   SSP1(%rsp), %xmm9
    mulsd   %xmm5, %xmm9
    movsd   SSP2(%rsp), %xmm10
    mulsd   %xmm6, %xmm10
    addsd   %xmm10, %xmm9
    movsd   SSP3(%rsp), %xmm10
    mulsd   %xmm7, %xmm10
    addsd   %xmm10, %xmm9
    mulsd   OFF_FC(%rsp), %xmm9         /* f_C * ...                  */
    movsd   .Lc_one(%rip), %xmm10
    subsd   OFF_FC(%rsp), %xmm10        /* 1 - f_C                    */
    movsd   SZ(%rsp), %xmm11
    mulsd   %xmm10, %xmm11
    addsd   %xmm11, %xmm9               /* q+                         */
    movsd   %xmm9, OFF_QP(%rsp)

    /* q- with g^- = (0.3, 0.6, 0.1)                                   */
    movsd   .Lc_pt3(%rip), %xmm5
    mulsd   SQT1(%rsp), %xmm5
    movsd   .Lc_pt6(%rip), %xmm6
    mulsd   SQT2(%rsp), %xmm6
    movsd   .Lc_pt1(%rip), %xmm7
    mulsd   SQT3(%rsp), %xmm7
    movapd  %xmm5, %xmm8
    addsd   %xmm6, %xmm8
    addsd   %xmm7, %xmm8
    divsd   %xmm8, %xmm5
    divsd   %xmm8, %xmm6
    divsd   %xmm8, %xmm7
    movsd   SSM1(%rsp), %xmm9
    mulsd   %xmm5, %xmm9
    movsd   SSM2(%rsp), %xmm10
    mulsd   %xmm6, %xmm10
    addsd   %xmm10, %xmm9
    movsd   SSM3(%rsp), %xmm10
    mulsd   %xmm7, %xmm10
    addsd   %xmm10, %xmm9
    mulsd   OFF_FC(%rsp), %xmm9
    movsd   .Lc_one(%rip), %xmm10
    subsd   OFF_FC(%rsp), %xmm10
    movsd   SZ(%rsp), %xmm11
    mulsd   %xmm10, %xmm11
    addsd   %xmm11, %xmm9               /* q-                         */
    movsd   %xmm9, OFF_QM(%rsp)

    /* extremum limiter: both -> q_0 if (q+-q0)(q0-q-) <= 0            */
    movsd   OFF_QP(%rsp), %xmm5
    movsd   OFF_QM(%rsp), %xmm6
    movsd   SZ(%rsp), %xmm7
    movapd  %xmm5, %xmm8
    subsd   %xmm7, %xmm8                /* q+ - q0                    */
    movapd  %xmm7, %xmm9
    subsd   %xmm6, %xmm9                /* q0 - q-                    */
    mulsd   %xmm9, %xmm8
    xorpd   %xmm10, %xmm10
    ucomisd %xmm10, %xmm8
    jbe     1f
    movsd   %xmm5, (%r10)
    movsd   %xmm6, (%r11)
    jmp     4f
1:
    movsd   %xmm7, (%r10)
    movsd   %xmm7, (%r11)
4:

    addq    $8, %r9
    addq    $8, %r10
    addq    $8, %r11
    decl    %ecx
    jnz     .Lvarloop

    incq    %r12
    cmpq    $2, %r12
    jl      .Lcellloop

/* ================================================================== */
/*  Face states: V_L = Q+ of cell f-1, V_R = Q- of cell f               */
/* ================================================================== */
    movsd   QPA0(%rsp), %xmm0
    maxsd   %xmm13, %xmm0               /* rho_L >= smalldens         */
    movsd   %xmm0, QPA0(%rsp)
    movsd   QPA4(%rsp), %xmm0
    maxsd   %xmm14, %xmm0               /* p_L >= smallpres           */
    movsd   %xmm0, QPA4(%rsp)

    movsd   QMB0(%rsp), %xmm0
    maxsd   %xmm13, %xmm0
    movsd   %xmm0, QMB0(%rsp)
    movsd   QMB4(%rsp), %xmm0
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, QMB4(%rsp)

    /* H = (shock_A != 0) || (shock_B != 0)                            */
    movq    (%r14,%rbx,8), %rax
    orq     8(%r14,%rbx,8), %rax
    movq    %rax, OFF_H(%rsp)

    /* ---- degenerate test: 0 < x < tiny ---------------------------- */
    movl    $0, OFF_DEG(%rsp)

    movsd   QPA0(%rsp), %xmm0
    ucomisd .Lc_zero(%rip), %xmm0
    jbe     1f
    ucomisd %xmm12, %xmm0
    jb      2f
    jmp     1f
2:  movl    $1, OFF_DEG(%rsp)
1:
    movsd   QPA4(%rsp), %xmm0
    ucomisd .Lc_zero(%rip), %xmm0
    jbe     1f
    ucomisd %xmm12, %xmm0
    jb      2f
    jmp     1f
2:  movl    $1, OFF_DEG(%rsp)
1:
    movsd   QMB0(%rsp), %xmm0
    ucomisd .Lc_zero(%rip), %xmm0
    jbe     1f
    ucomisd %xmm12, %xmm0
    jb      2f
    jmp     1f
2:  movl    $1, OFF_DEG(%rsp)
1:
    movsd   QMB4(%rsp), %xmm0
    ucomisd .Lc_zero(%rip), %xmm0
    jbe     1f
    ucomisd %xmm12, %xmm0
    jb      2f
    jmp     1f
2:  movl    $1, OFF_DEG(%rsp)
1:

    cmpl    $0, OFF_DEG(%rsp)
    jne     .Ldegen

    /* ---- sound speeds and signal speeds --------------------------- */
    movsd   QPA5(%rsp), %xmm0
    mulsd   QPA4(%rsp), %xmm0
    divsd   QPA0(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, OFF_CL(%rsp)

    movsd   QMB5(%rsp), %xmm0
    mulsd   QMB4(%rsp), %xmm0
    divsd   QMB0(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, OFF_CR(%rsp)

    movsd   QPA1(%rsp), %xmm0
    subsd   OFF_CL(%rsp), %xmm0
    movsd   QMB1(%rsp), %xmm1
    subsd   OFF_CR(%rsp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, OFF_SL(%rsp)         /* S_L                        */

    movsd   QPA1(%rsp), %xmm0
    addsd   OFF_CL(%rsp), %xmm0
    movsd   QMB1(%rsp), %xmm1
    addsd   OFF_CR(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, OFF_SR(%rsp)         /* S_R                        */

    /* ---- total energy per volume --------------------------------- */
    movsd   QPA1(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   QPA2(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   QPA3(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   QPA0(%rsp), %xmm0
    mulsd   .Lc_half(%rip), %xmm0
    addsd   QPA6(%rsp), %xmm0
    movsd   %xmm0, OFF_EL(%rsp)

    movsd   QMB1(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   QMB2(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   QMB3(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   QMB0(%rsp), %xmm0
    mulsd   .Lc_half(%rip), %xmm0
    addsd   QMB6(%rsp), %xmm0
    movsd   %xmm0, OFF_ER(%rsp)

    /* ---- U_L and F_L --------------------------------------------- */
    movsd   QPA0(%rsp), %xmm0
    movsd   %xmm0, UL0(%rsp)
    movsd   QPA1(%rsp), %xmm1
    movapd  %xmm1, %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, UL1(%rsp)
    movsd   QPA2(%rsp), %xmm3
    mulsd   %xmm0, %xmm3
    movsd   %xmm3, UL2(%rsp)
    movsd   QPA3(%rsp), %xmm4
    mulsd   %xmm0, %xmm4
    movsd   %xmm4, UL3(%rsp)
    movsd   OFF_EL(%rsp), %xmm5
    movsd   %xmm5, UL4(%rsp)

    movsd   %xmm2, FL0(%rsp)
    movapd  %xmm2, %xmm6
    mulsd   %xmm1, %xmm6
    addsd   QPA4(%rsp), %xmm6
    movsd   %xmm6, FL1(%rsp)
    movapd  %xmm2, %xmm6
    mulsd   QPA2(%rsp), %xmm6
    movsd   %xmm6, FL2(%rsp)
    movapd  %xmm2, %xmm6
    mulsd   QPA3(%rsp), %xmm6
    movsd   %xmm6, FL3(%rsp)
    movapd  %xmm5, %xmm6
    addsd   QPA4(%rsp), %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, FL4(%rsp)

    /* ---- U_R and F_R --------------------------------------------- */
    movsd   QMB0(%rsp), %xmm0
    movsd   %xmm0, UR0(%rsp)
    movsd   QMB1(%rsp), %xmm1
    movapd  %xmm1, %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, UR1(%rsp)
    movsd   QMB2(%rsp), %xmm3
    mulsd   %xmm0, %xmm3
    movsd   %xmm3, UR2(%rsp)
    movsd   QMB3(%rsp), %xmm4
    mulsd   %xmm0, %xmm4
    movsd   %xmm4, UR3(%rsp)
    movsd   OFF_ER(%rsp), %xmm5
    movsd   %xmm5, UR4(%rsp)

    movsd   %xmm2, FR0(%rsp)
    movapd  %xmm2, %xmm6
    mulsd   %xmm1, %xmm6
    addsd   QMB4(%rsp), %xmm6
    movsd   %xmm6, FR1(%rsp)
    movapd  %xmm2, %xmm6
    mulsd   QMB2(%rsp), %xmm6
    movsd   %xmm6, FR2(%rsp)
    movapd  %xmm2, %xmm6
    mulsd   QMB3(%rsp), %xmm6
    movsd   %xmm6, FR3(%rsp)
    movapd  %xmm5, %xmm6
    addsd   QMB4(%rsp), %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, FR4(%rsp)

    /* ---- N_s = S_s - u_s ----------------------------------------- */
    movsd   OFF_SL(%rsp), %xmm0
    subsd   QPA1(%rsp), %xmm0
    movsd   %xmm0, OFF_NL(%rsp)
    movsd   OFF_SR(%rsp), %xmm0
    subsd   QMB1(%rsp), %xmm0
    movsd   %xmm0, OFF_NR(%rsp)

    /* ---- q* ------------------------------------------------------ */
    movsd   QMB0(%rsp), %xmm0
    mulsd   OFF_NR(%rsp), %xmm0          /* rho_R (S_R-u_R)           */
    movsd   QPA0(%rsp), %xmm1
    mulsd   OFF_NL(%rsp), %xmm1          /* rho_L (S_L-u_L)           */
    movapd  %xmm0, %xmm2
    subsd   %xmm1, %xmm2
    movsd   %xmm2, OFF_DEN(%rsp)

    movsd   QMB1(%rsp), %xmm3
    mulsd   QMB0(%rsp), %xmm3
    mulsd   OFF_NR(%rsp), %xmm3          /* rho_R u_R N_R             */
    movsd   QPA1(%rsp), %xmm4
    mulsd   QPA0(%rsp), %xmm4
    mulsd   OFF_NL(%rsp), %xmm4          /* rho_L u_L N_L             */
    subsd   %xmm4, %xmm3
    addsd   QPA4(%rsp), %xmm3
    subsd   QMB4(%rsp), %xmm3
    divsd   %xmm2, %xmm3
    movsd   %xmm3, OFF_QSTAR(%rsp)

    /* ---- p* = rho_L N_L (q*-u_L) + p_L --------------------------- */
    movsd   %xmm3, %xmm0
    subsd   QPA1(%rsp), %xmm0
    mulsd   QPA0(%rsp), %xmm0
    mulsd   OFF_NL(%rsp), %xmm0
    addsd   QPA4(%rsp), %xmm0
    movsd   %xmm0, OFF_PSTAR(%rsp)

    /* ---- D_s = S_s - q* ------------------------------------------ */
    movsd   OFF_SL(%rsp), %xmm0
    subsd   %xmm3, %xmm0
    movsd   %xmm0, OFF_DL(%rsp)
    movsd   OFF_SR(%rsp), %xmm0
    subsd   %xmm3, %xmm0
    movsd   %xmm0, OFF_DR(%rsp)

    /* ---- U*_L ---------------------------------------------------- */
    movsd   QPA0(%rsp), %xmm0
    mulsd   OFF_NL(%rsp), %xmm0
    divsd   OFF_DL(%rsp), %xmm0
    movsd   %xmm0, USL0(%rsp)
    movapd  %xmm0, %xmm1
    mulsd   OFF_QSTAR(%rsp), %xmm1
    movsd   %xmm1, USL1(%rsp)
    movsd   QPA0(%rsp), %xmm2
    mulsd   QPA2(%rsp), %xmm2
    mulsd   OFF_NL(%rsp), %xmm2
    divsd   OFF_DL(%rsp), %xmm2
    movsd   %xmm2, USL2(%rsp)
    movsd   QPA0(%rsp), %xmm2
    mulsd   QPA3(%rsp), %xmm2
    mulsd   OFF_NL(%rsp), %xmm2
    divsd   OFF_DL(%rsp), %xmm2
    movsd   %xmm2, USL3(%rsp)
    movsd   OFF_EL(%rsp), %xmm3
    mulsd   OFF_NL(%rsp), %xmm3
    movsd   OFF_PSTAR(%rsp), %xmm4
    mulsd   OFF_QSTAR(%rsp), %xmm4
    addsd   %xmm4, %xmm3
    movsd   QPA4(%rsp), %xmm4
    mulsd   QPA1(%rsp), %xmm4
    subsd   %xmm4, %xmm3
    divsd   OFF_DL(%rsp), %xmm3
    movsd   %xmm3, USL4(%rsp)

    /* ---- U*_R ---------------------------------------------------- */
    movsd   QMB0(%rsp), %xmm0
    mulsd   OFF_NR(%rsp), %xmm0
    divsd   OFF_DR(%rsp), %xmm0
    movsd   %xmm0, USR0(%rsp)
    movapd  %xmm0, %xmm1
    mulsd   OFF_QSTAR(%rsp), %xmm1
    movsd   %xmm1, USR1(%rsp)
    movsd   QMB0(%rsp), %xmm2
    mulsd   QMB2(%rsp), %xmm2
    mulsd   OFF_NR(%rsp), %xmm2
    divsd   OFF_DR(%rsp), %xmm2
    movsd   %xmm2, USR2(%rsp)
    movsd   QMB0(%rsp), %xmm2
    mulsd   QMB3(%rsp), %xmm2
    mulsd   OFF_NR(%rsp), %xmm2
    divsd   OFF_DR(%rsp), %xmm2
    movsd   %xmm2, USR3(%rsp)
    movsd   OFF_ER(%rsp), %xmm3
    mulsd   OFF_NR(%rsp), %xmm3
    movsd   OFF_PSTAR(%rsp), %xmm4
    mulsd   OFF_QSTAR(%rsp), %xmm4
    addsd   %xmm4, %xmm3
    movsd   QMB4(%rsp), %xmm4
    mulsd   QMB1(%rsp), %xmm4
    subsd   %xmm4, %xmm3
    divsd   OFF_DR(%rsp), %xmm3
    movsd   %xmm3, USR4(%rsp)

    /* ---- branch fluxes: F_L + S_L(U*_L-U_L), F_R + S_R(U*_R-U_R) -- */
    ACCFLUX BL0, FL0, USL0, UL0, OFF_SL
    ACCFLUX BR0, FR0, USR0, UR0, OFF_SR

    /* ---- flux selection ------------------------------------------ */
    movq    OFF_HYB(%rsp), %rax
    testq   %rax, %rax
    jz      .Lnohyb
    movq    OFF_H(%rsp), %rax
    testq   %rax, %rax
    jz      .Lnohyb

    /* ---- hybrid (HLL) branch ------------------------------------- */
    xorpd   %xmm1, %xmm1
    movsd   OFF_SL(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    ja      .Lhyb_L                     /* S_L > 0 -> F_L             */
    movsd   OFF_SR(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jb      .Lhyb_R                     /* S_R < 0 -> F_R             */

    /* (S_R F_L - S_L F_R + S_R S_L (U_R-U_L)) / (S_R - S_L)          */
    movsd   OFF_SR(%rsp), %xmm8
    movsd   OFF_SL(%rsp), %xmm9
    movapd  %xmm8, %xmm10
    mulsd   %xmm9, %xmm10               /* S_R*S_L                   */
    movapd  %xmm8, %xmm11
    subsd   %xmm9, %xmm11               /* S_R - S_L                 */

    movsd   FL0(%rsp), %xmm0
    mulsd   %xmm8, %xmm0
    movsd   FR0(%rsp), %xmm1
    mulsd   %xmm9, %xmm1
    subsd   %xmm1, %xmm0
    movsd   UR0(%rsp), %xmm1
    subsd   UL0(%rsp), %xmm1
    mulsd   %xmm10, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm11, %xmm0
    movsd   %xmm0, OUT0(%rsp)

    movsd   FL1(%rsp), %xmm0
    mulsd   %xmm8, %xmm0
    movsd   FR1(%rsp), %xmm1
    mulsd   %xmm9, %xmm1
    subsd   %xmm1, %xmm0
    movsd   UR1(%rsp), %xmm1
    subsd   UL1(%rsp), %xmm1
    mulsd   %xmm10, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm11, %xmm0
    movsd   %xmm0, OUT1(%rsp)

    movsd   FL2(%rsp), %xmm0
    mulsd   %xmm8, %xmm0
    movsd   FR2(%rsp), %xmm1
    mulsd   %xmm9, %xmm1
    subsd   %xmm1, %xmm0
    movsd   UR2(%rsp), %xmm1
    subsd   UL2(%rsp), %xmm1
    mulsd   %xmm10, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm11, %xmm0
    movsd   %xmm0, OUT2(%rsp)

    movsd   FL3(%rsp), %xmm0
    mulsd   %xmm8, %xmm0
    movsd   FR3(%rsp), %xmm1
    mulsd   %xmm9, %xmm1
    subsd   %xmm1, %xmm0
    movsd   UR3(%rsp), %xmm1
    subsd   UL3(%rsp), %xmm1
    mulsd   %xmm10, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm11, %xmm0
    movsd   %xmm0, OUT3(%rsp)

    movsd   FL4(%rsp), %xmm0
    mulsd   %xmm8, %xmm0
    movsd   FR4(%rsp), %xmm1
    mulsd   %xmm9, %xmm1
    subsd   %xmm1, %xmm0
    movsd   UR4(%rsp), %xmm1
    subsd   UL4(%rsp), %xmm1
    mulsd   %xmm10, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm11, %xmm0
    movsd   %xmm0, OUT4(%rsp)
    jmp     .Lvisc

.Lhyb_L:
    CPY5    OUT0, FL0
    jmp     .Lvisc
.Lhyb_R:
    CPY5    OUT0, FR0
    jmp     .Lvisc

    /* ---- non-hybrid (HLLC) branch -------------------------------- */
.Lnohyb:
    xorpd   %xmm1, %xmm1
    movsd   OFF_SL(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jae     .LoutL                      /* S_L >= 0 -> F_L            */
    movsd   OFF_QSTAR(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jae     .LoutBL                     /* q* >= 0 -> F_L+S_L(U*L-U_L)*/
    movsd   OFF_SR(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jae     .LoutBR                     /* S_R >= 0                   */
    CPY5    OUT0, FR0
    jmp     .Lvisc

.LoutL:
    CPY5    OUT0, FL0
    jmp     .Lvisc
.LoutBL:
    ACCFLUX OUT0, FL0, USL0, UL0, OFF_SL
    jmp     .Lvisc
.LoutBR:
    ACCFLUX OUT0, FR0, USR0, UR0, OFF_SR
    jmp     .Lvisc

    /* ---- zero Riemann flux --------------------------------------- */
.Ldegen:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, OUT0(%rsp)
    movsd   %xmm0, OUT1(%rsp)
    movsd   %xmm0, OUT2(%rsp)
    movsd   %xmm0, OUT3(%rsp)
    movsd   %xmm0, OUT4(%rsp)

/* ================================================================== */
/*  Artificial viscosity and store                                     */
/* ================================================================== */
.Lvisc:
    movq    OFF_BASEA(%rsp), %rax
    addq    $112, %rax                  /* cell A = f-1               */
    movq    %rax, %rcx
    addq    $56, %rcx                   /* cell B = f                 */

    /* nu = cvisc * max(u_A - u_B, 0)                                  */
    movsd   8(%rax), %xmm0
    subsd   8(%rcx), %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, OFF_NU(%rsp)

    /* W_A = (rho, rho*u, rho*v, rho*w, E^v)                           */
    movsd    0(%rax), %xmm0
    movsd   %xmm0, WA0(%rsp)
    movsd    8(%rax), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, WA1(%rsp)
    movsd   16(%rax), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, WA2(%rsp)
    movsd   24(%rax), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, WA3(%rsp)
    movsd    8(%rax), %xmm2
    mulsd   %xmm2, %xmm2
    movsd   16(%rax), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    movsd   24(%rax), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    mulsd    0(%rax), %xmm2
    mulsd   .Lc_half(%rip), %xmm2
    addsd   48(%rax), %xmm2
    movsd   %xmm2, WA4(%rsp)

    /* W_B                                                             */
    movsd    0(%rcx), %xmm0
    movsd   %xmm0, WB0(%rsp)
    movsd    8(%rcx), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, WB1(%rsp)
    movsd   16(%rcx), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, WB2(%rsp)
    movsd   24(%rcx), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, WB3(%rsp)
    movsd    8(%rcx), %xmm2
    mulsd   %xmm2, %xmm2
    movsd   16(%rcx), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    movsd   24(%rcx), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    mulsd    0(%rcx), %xmm2
    mulsd   .Lc_half(%rip), %xmm2
    addsd   48(%rcx), %xmm2
    movsd   %xmm2, WB4(%rsp)

    /* flux[5f+v] = OUT[v] + nu*(W_A[v] - W_B[v])                      */
    imulq   $40, %rbx, %rdi
    addq    %r15, %rdi

    movsd   OUT0(%rsp), %xmm0
    movsd   WA0(%rsp), %xmm1
    subsd   WB0(%rsp), %xmm1
    mulsd   OFF_NU(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 0(%rdi)

    movsd   OUT1(%rsp), %xmm0
    movsd   WA1(%rsp), %xmm1
    subsd   WB1(%rsp), %xmm1
    mulsd   OFF_NU(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 8(%rdi)

    movsd   OUT2(%rsp), %xmm0
    movsd   WA2(%rsp), %xmm1
    subsd   WB2(%rsp), %xmm1
    mulsd   OFF_NU(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 16(%rdi)

    movsd   OUT3(%rsp), %xmm0
    movsd   WA3(%rsp), %xmm1
    subsd   WB3(%rsp), %xmm1
    mulsd   OFF_NU(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 24(%rdi)

    movsd   OUT4(%rsp), %xmm0
    movsd   WA4(%rsp), %xmm1
    subsd   WB4(%rsp), %xmm1
    mulsd   OFF_NU(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%rdi)

    /* next face                                                       */
    addq    $1, %rbx
    cmpq    OFF_N(%rsp), %rbx
    jle     .Lfloop

    addq    $LOCALS, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    leave
    ret

    .size spark_faceflux, .-spark_faceflux

/* ------------------------------------------------------------------ */
/* constants                                                           */
/* ------------------------------------------------------------------ */
    .section .rodata
    .align 16
.Lc_zero:    .double  0.0
.Lc_one:     .double  1.0
.Lc_half:    .double  0.5
.Lc_quarter: .double  0.25
.Lc_third:   .double  0.333333333333333314829616256247
.Lc_16:      .double  0.166666666666666657414808128124
.Lc_56:      .double  0.833333333333333287074040640619
.Lc_76:      .double  1.166666666666666517468674793987
.Lc_116:     .double  1.833333333333333259937520082314
.Lc_13o12:   .double  1.083333333333333259937520082314
.Lc_1e36:    .double  1e-36
.Lc_eta:     .double  1e-99
.Lc_pt1:     .double  0.100000000000000005551115123126
.Lc_pt3:     .double  0.299999999999999988897769753748
.Lc_pt6:     .double  0.599999999999999977795539507497
.Lc_085:     .double  0.849999999999999977795539507497
.Lc_075:     .double  0.75
.Lc_01:      .double  0.100000000000000005551115123126
.Lc_05:      .double  0.5
.Lc_absmask: .quad    0x7fffffffffffffff
