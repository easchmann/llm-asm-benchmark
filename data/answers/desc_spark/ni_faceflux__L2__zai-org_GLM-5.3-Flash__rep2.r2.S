/* call-id: 242211 */
    .set S_TINY, 0
    .set S_SD, 8
    .set S_SP, 16
    .set S_CV, 24
    .set S_FA, 32
    .set S_FB, 40
    .set S_F0, 48
    .set S_F1, 56
    .set S_F2, 64
    .set S_F3, 72
    .set S_F4, 80
    .set S_FL0, 88
    .set S_FL1, 96
    .set S_FL2, 104
    .set S_FL3, 112
    .set S_FL4, 120
    .set S_FR0, 128
    .set S_FR1, 136
    .set S_FR2, 144
    .set S_FR3, 152
    .set S_FR4, 160
    .set S_TR, 168
    .set S_VL0, 176
    .set S_VL1, 184
    .set S_VL2, 192
    .set S_VL3, 200
    .set S_VL4, 208
    .set S_VL5, 216
    .set S_VL6, 224
    .set S_VR0, 232
    .set S_VR1, 240
    .set S_VR2, 248
    .set S_VR3, 256
    .set S_VR4, 264
    .set S_VR5, 272
    .set S_VR6, 280
    .set S_QNL, 288
    .set S_QDEN, 296
    .set S_QS, 304
    .set S_DL, 312
    .set S_DR, 320
    .set S_PS, 328
    .set S_UL0, 336
    .set S_UL1, 344
    .set S_UL2, 352
    .set S_UL3, 360
    .set S_UL4, 368
    .set S_UR0, 376
    .set S_UR1, 384
    .set S_UR2, 392
    .set S_UR3, 400
    .set S_UR4, 408
    .set S_FRAMESZ, 416

    .text
    .globl ni_faceflux
    .type  ni_faceflux, @function

/* ------------------------------------------------------------------ */
/* FLATTEN areg, fdest                                                */
/*  areg: address of p_C (cell centre pressure of cell C)             */
/*  fdest: stack slot to store f_C                                    */
/*  relative to areg: p_{C-2}=-112 p_{C-1}=-56 p_{C+1}=+56 p_{C+2}=+112*/
/*  gamma_C=+8, u_C=-24, u_{C+1}=+32                                  */
/* ------------------------------------------------------------------ */
.macro FLATTEN areg, fdest
    movsd    56(\areg), %xmm0          /* p_{C+1} */
    movsd   -56(\areg), %xmm1          /* p_{C-1} */
    movapd   %xmm0, %xmm4
    subsd    %xmm1, %xmm4
    andpd    LABSMASK(%rip), %xmm4     /* dp = |p_{C+1}-p_{C-1}| */
    movsd   112(\areg), %xmm2          /* p_{C+2} */
    movsd  -112(\areg), %xmm3          /* p_{C-2} */
    movapd   %xmm2, %xmm5
    subsd    %xmm3, %xmm5
    andpd    LABSMASK(%rip), %xmm5
    maxsd    LETAC(%rip), %xmm5        /* max(eta, |p_{C+2}-p_{C-2}|) */
    movapd   %xmm4, %xmm6
    divsd    %xmm5, %xmm6              /* b */
    movsd    LC085(%rip), %xmm7
    subsd    %xmm6, %xmm7              /* 0.85 - b */
    divsd    LC010(%rip), %xmm7        /* / (0.85 - 0.75) */
    minsd    LONEC(%rip), %xmm7
    maxsd    LZEROC(%rip), %xmm7       /* a_C */
    movsd    8(\areg), %xmm8           /* gamma_C */
    movsd    (\areg), %xmm9            /* p_C */
    mulsd    %xmm9, %xmm8              /* gamma p */
    movapd   %xmm4, %xmm10
    divsd    %xmm8, %xmm10             /* Z_C */
    movsd    LC075(%rip), %xmm11
    subsd    %xmm10, %xmm11            /* 0.75 - Z */
    mulsd    LTWO(%rip), %xmm11        /* / 0.5 (exact) */
    minsd    LONEC(%rip), %xmm11       /* min(1, ...) */
    movsd   -24(\areg), %xmm12         /* u_C */
    movsd    32(\areg), %xmm13         /* u_{C+1} */
    movsd    LONEC(%rip), %xmm14       /* default f_C = 1 */
    comisd   %xmm12, %xmm13            /* u_{C+1} < u_C ? */
    jae      33f
    movapd   %xmm11, %xmm14
    maxsd    %xmm7, %xmm14             /* f_C = max(a_C, min(1,...)) */
33: movsd    %xmm14, \fdest
.endm

/* ------------------------------------------------------------------ */
/* WENO areg, fslot, dP, dM                                           */
/*  areg: address of q_0 (cell value of cell C for one variable)       */
/*        distribution a=q_{-2} b=q_{-1} c=q0 d=q1 e=q2                */
/*  fslot: stack slot holding f_C                                     */
/*  dP,dM: registers holding destination addresses for q+, q-          */
/* ------------------------------------------------------------------ */
.macro WENO areg, fslot, dP, dM
    movsd  -112(\areg), %xmm0          /* a */
    movsd  -56(\areg), %xmm1           /* b */
    movsd   (\areg), %xmm2             /* c */
    movsd   56(\areg), %xmm3           /* d */
    movsd  112(\areg), %xmm4           /* e */

    /* beta1 = 13/12 (a-2b+c)^2 + 1/4 (a-4b+3c)^2 */
    movapd  %xmm1, %xmm5
    addsd   %xmm1, %xmm5               /* 2b */
    movapd  %xmm0, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm2, %xmm6               /* t1 = a-2b+c */
    movapd  %xmm5, %xmm7
    addsd   %xmm5, %xmm7               /* 4b */
    movapd  %xmm2, %xmm8
    addsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8               /* 3c */
    movapd  %xmm0, %xmm9
    subsd   %xmm7, %xmm9
    addsd   %xmm8, %xmm9               /* s1 = a-4b+3c */
    mulsd   %xmm6, %xmm6
    mulsd   %xmm9, %xmm9
    mulsd   LK1312(%rip), %xmm6
    mulsd   LK025(%rip), %xmm9
    addsd   %xmm9, %xmm6
    movapd  %xmm6, %xmm8               /* beta1 */

    /* beta2 = 13/12 (b-2c+d)^2 + 1/4 (b-d)^2 */
    movapd  %xmm2, %xmm6
    addsd   %xmm2, %xmm6               /* 2c */
    movapd  %xmm1, %xmm7
    subsd   %xmm6, %xmm7
    addsd   %xmm3, %xmm7               /* t2 */
    movapd  %xmm1, %xmm9
    subsd   %xmm3, %xmm9               /* b-d */
    mulsd   %xmm7, %xmm7
    mulsd   %xmm9, %xmm9
    mulsd   LK1312(%rip), %xmm7
    mulsd   LK025(%rip), %xmm9
    addsd   %xmm9, %xmm7
    movapd  %xmm7, %xmm9               /* beta2 */

    /* beta3 = 13/12 (c-2d+e)^2 + 1/4 (3c-4d+e)^2 */
    movapd  %xmm3, %xmm5
    addsd   %xmm3, %xmm5               /* 2d */
    movapd  %xmm2, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm4, %xmm6               /* t3 */
    movapd  %xmm2, %xmm7
    addsd   %xmm2, %xmm7
    addsd   %xmm2, %xmm7               /* 3c */
    movapd  %xmm5, %xmm10
    addsd   %xmm5, %xmm10              /* 4d */
    subsd   %xmm10, %xmm7
    addsd   %xmm4, %xmm7               /* s3 */
    mulsd   %xmm6, %xmm6
    mulsd   %xmm7, %xmm7
    mulsd   LK1312(%rip), %xmm6
    mulsd   LK025(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movapd  %xmm6, %xmm10              /* beta3 */

    /* tau5 = |beta1 - beta3| */
    movapd  %xmm8, %xmm11
    subsd   %xmm10, %xmm11
    andpd   LABSMASK(%rip), %xmm11
    movapd  %xmm11, %xmm12

    /* alpha+ (g+ = 0.1, 0.6, 0.3) */
    movapd  %xmm8, %xmm5
    addsd   LK1E36(%rip), %xmm5
    movapd  %xmm11, %xmm6
    divsd   %xmm5, %xmm6
    addsd   LONEC(%rip), %xmm6
    mulsd   LG1P(%rip), %xmm6
    movapd  %xmm9, %xmm5
    addsd   LK1E36(%rip), %xmm5
    movapd  %xmm11, %xmm7
    divsd   %xmm5, %xmm7
    addsd   LONEC(%rip), %xmm7
    mulsd   LG2P(%rip), %xmm7
    movapd  %xmm10, %xmm5
    addsd   LK1E36(%rip), %xmm5
    movapd  %xmm11, %xmm13
    divsd   %xmm5, %xmm13
    addsd   LONEC(%rip), %xmm13
    mulsd   LG3P(%rip), %xmm13
    movapd  %xmm6, %xmm14
    addsd   %xmm7, %xmm14
    addsd   %xmm13, %xmm14
    divsd   %xmm14, %xmm6              /* w+1 */
    divsd   %xmm14, %xmm7              /* w+2 */
    divsd   %xmm14, %xmm13             /* w+3 */

    /* P polynomials, flatP accumulates in xmm11 */
    movsd   LC1_3(%rip), %xmm5
    movapd  %xmm0, %xmm11
    mulsd   %xmm5, %xmm11              /* a/3 */
    movsd   LC7_6(%rip), %xmm15
    movapd  %xmm1, %xmm5
    mulsd   %xmm15, %xmm5              /* 7b/6 */
    subsd   %xmm5, %xmm11
    movsd   LC11_6(%rip), %xmm15
    movapd  %xmm2, %xmm5
    mulsd   %xmm15, %xmm5              /* 11c/6 */
    addsd   %xmm5, %xmm11              /* P1 */
    mulsd   %xmm6, %xmm11              /* w+1 * P1 */

    movsd   LC5_6(%rip), %xmm15
    movapd  %xmm2, %xmm5
    mulsd   %xmm15, %xmm5              /* 5c/6 */
    movsd   LC1_3(%rip), %xmm15
    movapd  %xmm3, %xmm14
    mulsd   %xmm15, %xmm14             /* d/3 */
    addsd   %xmm14, %xmm5
    movsd   LC1_6(%rip), %xmm15
    movapd  %xmm1, %xmm14
    mulsd   %xmm15, %xmm14             /* b/6 */
    subsd   %xmm14, %xmm5              /* P2 */
    mulsd   %xmm7, %xmm5               /* w+2 * P2 */
    addsd   %xmm5, %xmm11

    movsd   LC1_3(%rip), %xmm15
    movapd  %xmm2, %xmm5
    mulsd   %xmm15, %xmm5              /* c/3 */
    movsd   LC5_6(%rip), %xmm15
    movapd  %xmm3, %xmm14
    mulsd   %xmm15, %xmm14             /* 5d/6 */
    addsd   %xmm14, %xmm5
    movsd   LC1_6(%rip), %xmm15
    movapd  %xmm4, %xmm14
    mulsd   %xmm15, %xmm14             /* e/6 */
    subsd   %xmm14, %xmm5              /* P3 */
    mulsd   %xmm13, %xmm5              /* w+3 * P3 */
    addsd   %xmm5, %xmm11              /* flatP */

    /* q+ = f*flatP + (1-f)*c */
    movsd   \fslot, %xmm5
    movsd   LONEC(%rip), %xmm14
    subsd   %xmm5, %xmm14              /* 1-f */
    mulsd   %xmm11, %xmm5              /* f*flatP */
    mulsd   %xmm2, %xmm14              /* (1-f)*c */
    addsd   %xmm14, %xmm5              /* q+ */
    movapd  %xmm5, %xmm15              /* save q+ */

    /* alpha- (g- = 0.3, 0.6, 0.1), tau5 in xmm12 */
    movapd  %xmm8, %xmm6
    addsd   LK1E36(%rip), %xmm6
    movapd  %xmm12, %xmm7
    divsd   %xmm6, %xmm7
    addsd   LONEC(%rip), %xmm7
    mulsd   LG1M(%rip), %xmm7
    movapd  %xmm9, %xmm6
    addsd   LK1E36(%rip), %xmm6
    movapd  %xmm12, %xmm13
    divsd   %xmm6, %xmm13
    addsd   LONEC(%rip), %xmm13
    mulsd   LG2M(%rip), %xmm13
    movapd  %xmm10, %xmm6
    addsd   LK1E36(%rip), %xmm6
    movapd  %xmm12, %xmm14
    divsd   %xmm6, %xmm14
    addsd   LONEC(%rip), %xmm14
    mulsd   LG3M(%rip), %xmm14
    movapd  %xmm7, %xmm6
    addsd   %xmm13, %xmm6
    addsd   %xmm14, %xmm6
    divsd   %xmm6, %xmm7               /* w-1 */
    divsd   %xmm6, %xmm13              /* w-2 */
    divsd   %xmm6, %xmm14              /* w-3 */

    /* M polynomials, flatM accumulates in xmm10 */
    movsd   LC1_6(%rip), %xmm5
    movapd  %xmm0, %xmm6
    mulsd   %xmm5, %xmm6               /* a/6 */
    movsd   LC5_6(%rip), %xmm8
    movapd  %xmm1, %xmm9
    mulsd   %xmm8, %xmm9               /* 5b/6 */
    movsd   LC1_3(%rip), %xmm8
    movapd  %xmm2, %xmm5
    mulsd   %xmm8, %xmm5               /* c/3 */
    addsd   %xmm5, %xmm9
    subsd   %xmm6, %xmm9               /* M1 */
    mulsd   %xmm7, %xmm9               /* w-1 * M1 */
    movapd  %xmm9, %xmm10

    movsd   LC1_3(%rip), %xmm5
    movapd  %xmm1, %xmm6
    mulsd   %xmm5, %xmm6               /* b/3 */
    movsd   LC5_6(%rip), %xmm8
    movapd  %xmm2, %xmm9
    mulsd   %xmm8, %xmm9               /* 5c/6 */
    movsd   LC1_6(%rip), %xmm8
    movapd  %xmm3, %xmm5
    mulsd   %xmm8, %xmm5               /* d/6 */
    addsd   %xmm9, %xmm6
    subsd   %xmm5, %xmm6               /* M2 */
    mulsd   %xmm13, %xmm6              /* w-2 * M2 */
    addsd   %xmm6, %xmm10

    movsd   LC11_6(%rip), %xmm5
    movapd  %xmm2, %xmm6
    mulsd   %xmm5, %xmm6               /* 11c/6 */
    movsd   LC7_6(%rip), %xmm8
    movapd  %xmm3, %xmm9
    mulsd   %xmm8, %xmm9               /* 7d/6 */
    movsd   LC1_3(%rip), %xmm8
    movapd  %xmm4, %xmm5
    mulsd   %xmm8, %xmm5               /* e/3 */
    subsd   %xmm9, %xmm6
    addsd   %xmm5, %xmm6               /* M3 */
    mulsd   %xmm14, %xmm6              /* w-3 * M3 */
    addsd   %xmm6, %xmm10              /* flatM */

    /* q- = f*flatM + (1-f)*c */
    movsd   \fslot, %xmm5
    movsd   LONEC(%rip), %xmm8
    subsd   %xmm5, %xmm8               /* 1-f */
    mulsd   %xmm10, %xmm5              /* f*flatM */
    mulsd   %xmm2, %xmm8               /* (1-f)*c */
    addsd   %xmm8, %xmm5               /* q- */

    /* limiter: if (q+ - c)(c - q-) <= 0 both become c */
    movapd  %xmm15, %xmm6
    subsd   %xmm2, %xmm6               /* q+ - c */
    movapd  %xmm2, %xmm9
    subsd   %xmm5, %xmm9               /* c - q- */
    mulsd   %xmm9, %xmm6
    xorpd   %xmm8, %xmm8
    comisd  %xmm8, %xmm6
    jbe     30f
    movsd   %xmm15, (\dP)
    movsd   %xmm5, (\dM)
    jmp     31f
30: movsd   %xmm2, (\dP)
    movsd   %xmm2, (\dM)
31:
.endm

ni_faceflux:
    pushq   %rbx
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $S_FRAMESZ, %rsp

    /* stash double arguments */
    movsd   %xmm0, S_TINY(%rsp)
    movsd   %xmm1, S_SD(%rsp)
    movsd   %xmm2, S_SP(%rsp)
    movsd   %xmm3, S_CV(%rsp)
    movq    %rdx, %r13                 /* shock pointer, advancing */
    leaq    S_TR(%rsp), %rdx           /* trash destination address */
    movq    %rcx, %r11                 /* hybrid */
    xorl    %ebx, %ebx                 /* rbx = 56*f */
    xorl    %r14d, %r14d               /* r14 = f */

.Lloop:
    /* ---- flattening: f_{f-1} (cell A) and f_f (cell B) ---- */
    leaq    144(%rsi,%rbx), %rax       /* p of cell f-1 */
    FLATTEN %rax, S_FA(%rsp)
    leaq    200(%rsi,%rbx), %rax       /* p of cell f */
    FLATTEN %rax, S_FB(%rsp)

    /* ---- WENO for cell A: q+_A -> VL, q-_A -> trash ---- */
    xorl    %r15d, %r15d
    leaq    112(%rsi,%rbx), %rax
    leaq    S_VL0(%rsp), %r9
1:  WENO    %rax, S_FA(%rsp), %r9, %rdx
    addq    $8, %rax
    addq    $8, %r9
    incq    %r15
    cmpq    $7, %r15
    jl      1b

    /* ---- WENO for cell B: q+_B -> trash, q-_B -> VR ---- */
    xorl    %r15d, %r15d
    leaq    168(%rsi,%rbx), %rax
    leaq    S_VR0(%rsp), %r9
2:  WENO    %rax, S_FB(%rsp), %rdx, %r9
    addq    $8, %rax
    addq    $8, %r9
    incq    %r15
    cmpq    $7, %r15
    jl      2b

    /* ---- floors on rho, p of both face states ---- */
    movsd   S_VL0(%rsp), %xmm0
    maxsd   S_SD(%rsp), %xmm0
    movsd   %xmm0, S_VL0(%rsp)
    movsd   S_VL4(%rsp), %xmm0
    maxsd   S_SP(%rsp), %xmm0
    movsd   %xmm0, S_VL4(%rsp)
    movsd   S_VR0(%rsp), %xmm0
    maxsd   S_SD(%rsp), %xmm0
    movsd   %xmm0, S_VR0(%rsp)
    movsd   S_VR4(%rsp), %xmm0
    maxsd   S_SP(%rsp), %xmm0
    movsd   %xmm0, S_VR4(%rsp)

    /* ---- H = (shock[f] != 0) | (shock[f+1] != 0) ---- */
    movq    (%r13), %rax
    orq     8(%r13), %rax
    xorl    %r10d, %r10d
    setne   %r10b

    /* ---- load face states ----
       xmm0 rhoL  1 uL  2 vL  3 wL  4 pL  5 gammaL  6 epsL
       xmm7 rhoR  8 uR  9 vR 10 wR 11 pR 12 gammaR 13 epsR */
    movsd   S_VL0(%rsp), %xmm0
    movsd   S_VL1(%rsp), %xmm1
    movsd   S_VL2(%rsp), %xmm2
    movsd   S_VL3(%rsp), %xmm3
    movsd   S_VL4(%rsp), %xmm4
    movsd   S_VL5(%rsp), %xmm5
    movsd   S_VL6(%rsp), %xmm6
    movsd   S_VR0(%rsp), %xmm7
    movsd   S_VR1(%rsp), %xmm8
    movsd   S_VR2(%rsp), %xmm9
    movsd   S_VR3(%rsp), %xmm10
    movsd   S_VR4(%rsp), %xmm11
    movsd   S_VR5(%rsp), %xmm12
    movsd   S_VR6(%rsp), %xmm13

    /* ---- degenerate check: (0 < rho < tiny) or (0 < p < tiny) ---- */
    movsd   S_TINY(%rsp), %xmm14
    xorpd   %xmm15, %xmm15
    comisd  %xmm14, %xmm0              /* rhoL vs tau */
    jae     1f
    comisd  %xmm15, %xmm0
    jbe     1f
    jmp     8f
1:  comisd  %xmm14, %xmm4              /* pL vs tau */
    jae     2f
    comisd  %xmm15, %xmm4
    jbe     2f
    jmp     8f
2:  comisd  %xmm14, %xmm7              /* rhoR vs tau */
    jae     3f
    comisd  %xmm15, %xmm7
    jbe     3f
    jmp     8f
3:  comisd  %xmm14, %xmm11             /* pR vs tau */
    jae     4f
    comisd  %xmm15, %xmm11
    jbe     4f
    jmp     8f
4:
    /* ---- sound speeds ---- */
    movapd  %xmm5, %xmm14
    mulsd   %xmm4, %xmm14              /* gammaL pL */
    divsd   %xmm0, %xmm14
    sqrtsd  %xmm14, %xmm14             /* cL */
    movapd  %xmm12, %xmm15
    mulsd   %xmm11, %xmm15             /* gammaR pR */
    divsd   %xmm7, %xmm15
    sqrtsd  %xmm15, %xmm15             /* cR */

    /* ---- total energies ---- */
    movapd  %xmm1, %xmm5
    mulsd   %xmm1, %xmm5               /* uL^2 */
    movapd  %xmm2, %xmm12
    mulsd   %xmm2, %xmm12
    addsd   %xmm12, %xmm5
    movapd  %xmm3, %xmm12
    mulsd   %xmm3, %xmm12
    addsd   %xmm12, %xmm5              /* |uL|^2 */
    mulsd   %xmm0, %xmm5
    mulsd   LHALFC(%rip), %xmm5
    addsd   %xmm6, %xmm5               /* E_L (epsL consumed) */
    movapd  %xmm8, %xmm6
    mulsd   %xmm8, %xmm6               /* uR^2 */
    movapd  %xmm9, %xmm12
    mulsd   %xmm9, %xmm12
    addsd   %xmm12, %xmm6
    movapd  %xmm10, %xmm12
    mulsd   %xmm10, %xmm12
    addsd   %xmm12, %xmm6              /* |uR|^2 */
    mulsd   %xmm7, %xmm6
    mulsd   LHALFC(%rip), %xmm6
    addsd   %xmm13, %xmm6              /* E_R */

    /* ---- S_L = min(uL-cL, uR-cR) ; S_R = max(uL+cL, uR+cR) ---- */
    movapd  %xmm1, %xmm12
    subsd   %xmm14, %xmm12             /* uL - cL */
    movapd  %xmm8, %xmm13
    subsd   %xmm15, %xmm13             /* uR - cR */
    minsd   %xmm13, %xmm12             /* S_L */
    movapd  %xmm1, %xmm13
    addsd   %xmm14, %xmm13             /* uL + cL */
    movapd  %xmm8, %xmm14
    addsd   %xmm15, %xmm14             /* uR + cR */
    maxsd   %xmm14, %xmm13             /* S_R */

    /* ---- F_L -> stack ---- */
    movapd  %xmm0, %xmm15
    mulsd   %xmm1, %xmm15              /* rhoL uL */
    movsd   %xmm15, S_FL0(%rsp)
    movapd  %xmm15, %xmm14
    mulsd   %xmm1, %xmm14
    addsd   %xmm4, %xmm14
    movsd   %xmm14, S_FL1(%rsp)
    movapd  %xmm15, %xmm14
    mulsd   %xmm2, %xmm14
    movsd   %xmm14, S_FL2(%rsp)
    movapd  %xmm15, %xmm14
    mulsd   %xmm3, %xmm14
    movsd   %xmm14, S_FL3(%rsp)
    movapd  %xmm5, %xmm14
    addsd   %xmm4, %xmm14
    mulsd   %xmm1, %xmm14
    movsd   %xmm14, S_FL4(%rsp)

    /* ---- F_R -> stack ---- */
    movapd  %xmm7, %xmm15
    mulsd   %xmm8, %xmm15              /* rhoR uR */
    movsd   %xmm15, S_FR0(%rsp)
    movapd  %xmm15, %xmm14
    mulsd   %xmm8, %xmm14
    addsd   %xmm11, %xmm14
    movsd   %xmm14, S_FR1(%rsp)
    movapd  %xmm15, %xmm14
    mulsd   %xmm9, %xmm14
    movsd   %xmm14, S_FR2(%rsp)
    movapd  %xmm15, %xmm14
    mulsd   %xmm10, %xmm14
    movsd   %xmm14, S_FR3(%rsp)
    movapd  %xmm6, %xmm14
    addsd   %xmm11, %xmm14
    mulsd   %xmm8, %xmm14
    movsd   %xmm14, S_FR4(%rsp)

    /* ---- q* ---- */
    movapd  %xmm13, %xmm14
    subsd   %xmm8, %xmm14              /* N_R = S_R - uR */
    movapd  %xmm12, %xmm15
    subsd   %xmm1, %xmm15              /* N_L = S_L - uL */
    mulsd   %xmm7, %xmm14              /* rhoR N_R */
    mulsd   %xmm0, %xmm15              /* rhoL N_L */
    movsd   %xmm15, S_QNL(%rsp)
    subsd   %xmm15, %xmm14             /* denominator */
    movsd   %xmm14, S_QDEN(%rsp)
    movsd   S_QNL(%rsp), %xmm15
    addsd   %xmm14, %xmm15             /* rhoR N_R */
    mulsd   %xmm8, %xmm15              /* rhoR uR N_R */
    movsd   S_QNL(%rsp), %xmm14
    mulsd   %xmm1, %xmm14              /* rhoL uL N_L */
    subsd   %xmm14, %xmm15
    addsd   %xmm4, %xmm15              /* + pL */
    subsd   %xmm11, %xmm15             /* - pR */
    divsd   S_QDEN(%rsp), %xmm15       /* q star */
    movsd   %xmm15, S_QS(%rsp)

    /* ---- D_L, D_R ---- */
    movapd  %xmm12, %xmm14
    subsd   S_QS(%rsp), %xmm14
    movsd   %xmm14, S_DL(%rsp)
    movapd  %xmm13, %xmm14
    subsd   S_QS(%rsp), %xmm14
    movsd   %xmm14, S_DR(%rsp)

    /* ---- p* = rhoL N_L (q* - uL) + pL ---- */
    movapd  %xmm12, %xmm14
    subsd   %xmm1, %xmm14              /* N_L */
    mulsd   %xmm0, %xmm14              /* rhoL N_L */
    movsd   S_QS(%rsp), %xmm15
    subsd   %xmm1, %xmm15              /* q* - uL */
    mulsd   %xmm14, %xmm15
    addsd   %xmm4, %xmm15              /* p* */
    movsd   %xmm15, S_PS(%rsp)

    /* ---- U*_L -> stack ---- */
    movapd  %xmm12, %xmm14
    subsd   %xmm1, %xmm14              /* N_L */
    mulsd   %xmm0, %xmm14              /* rhoL N_L */
    divsd   S_DL(%rsp), %xmm14
    movsd   %xmm14, S_UL0(%rsp)
    mulsd   S_QS(%rsp), %xmm14         /* A * q* */
    movsd   %xmm14, S_UL1(%rsp)
    movsd   S_UL0(%rsp), %xmm14
    mulsd   %xmm2, %xmm14              /* A * vL */
    movsd   %xmm14, S_UL2(%rsp)
    movsd   S_UL0(%rsp), %xmm14
    mulsd   %xmm3, %xmm14              /* A * wL */
    movsd   %xmm14, S_UL3(%rsp)
    movapd  %xmm12, %xmm14
    subsd   %xmm1, %xmm14              /* N_L */
    mulsd   %xmm5, %xmm14              /* E_L N_L */
    movsd   S_PS(%rsp), %xmm15
    mulsd   S_QS(%rsp), %xmm15         /* p* q* */
    addsd   %xmm15, %xmm14
    movapd  %xmm4, %xmm15
    mulsd   %xmm1, %xmm15              /* pL uL */
    subsd   %xmm15, %xmm14
    divsd   S_DL(%rsp), %xmm14
    movsd   %xmm14, S_UL4(%rsp)

    /* ---- U*_R -> stack ---- */
    movapd  %xmm13, %xmm14
    subsd   %xmm8, %xmm14              /* N_R */
    mulsd   %xmm7, %xmm14              /* rhoR N_R */
    divsd   S_DR(%rsp), %xmm14
    movsd   %xmm14, S_UR0(%rsp)
    mulsd   S_QS(%rsp), %xmm14         /* A * q* */
    movsd   %xmm14, S_UR1(%rsp)
    movsd   S_UR0(%rsp), %xmm14
    mulsd   %xmm9, %xmm14              /* A * vR */
    movsd   %xmm14, S_UR2(%rsp)
    movsd   S_UR0(%rsp), %xmm14
    mulsd   %xmm10, %xmm14             /* A * wR */
    movsd   %xmm14, S_UR3(%rsp)
    movapd  %xmm13, %xmm14
    subsd   %xmm8, %xmm14              /* N_R */
    mulsd   %xmm6, %xmm14              /* E_R N_R */
    movsd   S_PS(%rsp), %xmm15
    mulsd   S_QS(%rsp), %xmm15         /* p* q* */
    addsd   %xmm15, %xmm14
    movapd  %xmm11, %xmm15
    mulsd   %xmm8, %xmm15              /* pR uR */
    subsd   %xmm15, %xmm14
    divsd   S_DR(%rsp), %xmm14
    movsd   %xmm14, S_UR4(%rsp)

    /* ---- HLLC selection ---- */
    xorpd   %xmm15, %xmm15
    comisd  %xmm15, %xmm12             /* S_L >= 0 ? */
    jae     5f
    movsd   S_QS(%rsp), %xmm14
    comisd  %xmm15, %xmm14             /* q* >= 0 ? */
    jae     6f
    comisd  %xmm15, %xmm13             /* S_R >= 0 ? */
    jae     7f
    /* F^R = F_R */
    movsd   S_FR0(%rsp), %xmm0
    movsd   %xmm0, S_F0(%rsp)
    movsd   S_FR1(%rsp), %xmm0
    movsd   %xmm0, S_F1(%rsp)
    movsd   S_FR2(%rsp), %xmm0
    movsd   %xmm0, S_F2(%rsp)
    movsd   S_FR3(%rsp), %xmm0
    movsd   %xmm0, S_F3(%rsp)
    movsd   S_FR4(%rsp), %xmm0
    movsd   %xmm0, S_F4(%rsp)
    jmp     9f
    /* F^R = F_L */
5:  movsd   S_FL0(%rsp), %xmm0
    movsd   %xmm0, S_F0(%rsp)
    movsd   S_FL1(%rsp), %xmm0
    movsd   %xmm0, S_F1(%rsp)
    movsd   S_FL2(%rsp), %xmm0
    movsd   %xmm0, S_F2(%rsp)
    movsd   S_FL3(%rsp), %xmm0
    movsd   %xmm0, S_F3(%rsp)
    movsd   S_FL4(%rsp), %xmm0
    movsd   %xmm0, S_F4(%rsp)
    jmp     9f
    /* F^R = F_L + S_L (U*_L - U_L) */
6:  movsd   S_UL0(%rsp), %xmm14
    subsd   %xmm0, %xmm14              /* - rhoL */
    mulsd   %xmm12, %xmm14
    addsd   S_FL0(%rsp), %xmm14
    movsd   %xmm14, S_F0(%rsp)
    movsd   S_UL1(%rsp), %xmm14
    subsd   S_FL0(%rsp), %xmm14        /* - rhoL uL */
    mulsd   %xmm12, %xmm14
    addsd   S_FL1(%rsp), %xmm14
    movsd   %xmm14, S_F1(%rsp)
    movapd  %xmm0, %xmm15
    mulsd   %xmm2, %xmm15              /* rhoL vL */
    movsd   S_UL2(%rsp), %xmm14
    subsd   %xmm15, %xmm14             /* - rhoL vL */
    mulsd   %xmm12, %xmm14
    addsd   S_FL2(%rsp), %xmm14
    movsd   %xmm14, S_F2(%rsp)
    movapd  %xmm0, %xmm15
    mulsd   %xmm3, %xmm15              /* rhoL wL */
    movsd   S_UL3(%rsp), %xmm14
    subsd   %xmm15, %xmm14             /* - rhoL wL */
    mulsd   %xmm12, %xmm14
    addsd   S_FL3(%rsp), %xmm14
    movsd   %xmm14, S_F3(%rsp)
    movsd   S_UL4(%rsp), %xmm14
    subsd   %xmm5, %xmm14              /* - E_L */
    mulsd   %xmm12, %xmm14
    addsd   S_FL4(%rsp), %xmm14
    movsd   %xmm14, S_F4(%rsp)
    jmp     9f
    /* F^R = F_R + S_R (U*_R - U_R) */
7:  movsd   S_UR0(%rsp), %xmm14
    subsd   %xmm7, %xmm14              /* - rhoR */
    mulsd   %xmm13, %xmm14
    addsd   S_FR0(%rsp), %xmm14
    movsd   %xmm14, S_F0(%rsp)
    movsd   S_UR1(%rsp), %xmm14
    subsd   S_FR0(%rsp), %xmm14        /* - rhoR uR */
    mulsd   %xmm13, %xmm14
    addsd   S_FR1(%rsp), %xmm14
    movsd   %xmm14, S_F1(%rsp)
    movapd  %xmm7, %xmm15
    mulsd   %xmm9, %xmm15              /* rhoR vR */
    movsd   S_UR2(%rsp), %xmm14
    subsd   %xmm15, %xmm14             /* - rhoR vR */
    mulsd   %xmm13, %xmm14
    addsd   S_FR2(%rsp), %xmm14
    movsd   %xmm14, S_F2(%rsp)
    movapd  %xmm7, %xmm15
    mulsd   %xmm10, %xmm15             /* rhoR wR */
    movsd   S_UR3(%rsp), %xmm14
    subsd   %xmm15, %xmm14             /* - rhoR wR */
    mulsd   %xmm13, %xmm14
    addsd   S_FR3(%rsp), %xmm14
    movsd   %xmm14, S_F3(%rsp)
    movsd   S_UR4(%rsp), %xmm14
    subsd   %xmm6, %xmm14              /* - E_R */
    mulsd   %xmm13, %xmm14
    addsd   S_FR4(%rsp), %xmm14
    movsd   %xmm14, S_F4(%rsp)
    jmp     9f
    /* degenerate: F^R = 0 */
8:  xorpd   %xmm14, %xmm14
    movsd   %xmm14, S_F0(%rsp)
    movsd   %xmm14, S_F1(%rsp)
    movsd   %xmm14, S_F2(%rsp)
    movsd   %xmm14, S_F3(%rsp)
    movsd   %xmm14, S_F4(%rsp)
    jmp     14f

    /* ---- hybrid (HLL) flux overwrites when hybrid && H ---- */
9:  testq   %r11, %r11
    jz      14f
    testq   %r10, %r10
    jz      14f
    xorpd   %xmm15, %xmm15
    comisd  %xmm15, %xmm12             /* S_L > 0 ? */
    ja      16f
    comisd  %xmm15, %xmm13             /* S_R < 0 ? */
    jb      17f
    /* F = (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L) */
    movapd  %xmm13, %xmm14
    subsd   %xmm12, %xmm14             /* S_R - S_L */
    /* component 0: diff = rhoR - rhoL */
    movapd  %xmm7, %xmm15
    subsd   S_VL0(%rsp), %xmm15        /* rhoR - rhoL */
    movapd  %xmm13, %xmm1
    mulsd   %xmm12, %xmm1              /* S_R S_L */
    mulsd   %xmm15, %xmm1
    movsd   S_FL0(%rsp), %xmm0
    mulsd   %xmm13, %xmm0
    movsd   S_FR0(%rsp), %xmm15
    mulsd   %xmm12, %xmm15
    subsd   %xmm15, %xmm0
    addsd   %xmm1, %xmm0
    divsd   %xmm14, %xmm0
    movsd   %xmm0, S_F0(%rsp)
    /* component 1: diff = (rho u)_R - (rho u)_L */
    movsd   S_FR0(%rsp), %xmm15
    subsd   S_FL0(%rsp), %xmm15
    movapd  %xmm13, %xmm1
    mulsd   %xmm12, %xmm1
    mulsd   %xmm15, %xmm1
    movsd   S_FL1(%rsp), %xmm0
    mulsd   %xmm13, %xmm0
    movsd   S_FR1(%rsp), %xmm15
    mulsd   %xmm12, %xmm15
    subsd   %xmm15, %xmm0
    addsd   %xmm1, %xmm0
    divsd   %xmm14, %xmm0
    movsd   %xmm0, S_F1(%rsp)
    /* component 2: diff = (rho v)_R - (rho v)_L */
    movapd  %xmm7, %xmm15
    mulsd   %xmm9, %xmm15              /* rhoR vR */
    movsd   S_VL0(%rsp), %xmm1
    mulsd   %xmm2, %xmm1               /* rhoL vL */
    subsd   %xmm1, %xmm15
    movapd  %xmm13, %xmm1
    mulsd   %xmm12, %xmm1
    mulsd   %xmm15, %xmm1
    movsd   S_FL2(%rsp), %xmm0
    mulsd   %xmm13, %xmm0
    movsd   S_FR2(%rsp), %xmm15
    mulsd   %xmm12, %xmm15
    subsd   %xmm15, %xmm0
    addsd   %xmm1, %xmm0
    divsd   %xmm14, %xmm0
    movsd   %xmm0, S_F2(%rsp)
    /* component 3: diff = (rho w)_R - (rho w)_L */
    movapd  %xmm7, %xmm15
    mulsd   %xmm10, %xmm15             /* rhoR wR */
    movsd   S_VL0(%rsp), %xmm1
    mulsd   %xmm3, %xmm1               /* rhoL wL */
    subsd   %xmm1, %xmm15
    movapd  %xmm13, %xmm1
    mulsd   %xmm12, %xmm1
    mulsd   %xmm15, %xmm1
    movsd   S_FL3(%rsp), %xmm0
    mulsd   %xmm13, %xmm0
    movsd   S_FR3(%rsp), %xmm15
    mulsd   %xmm12, %xmm15
    subsd   %xmm15, %xmm0
    addsd   %xmm1, %xmm0
    divsd   %xmm14, %xmm0
    movsd   %xmm0, S_F3(%rsp)
    /* component 4: diff = E_R - E_L */
    movapd  %xmm6, %xmm15
    subsd   %xmm5, %xmm15
    movapd  %xmm13, %xmm1
    mulsd   %xmm12, %xmm1
    mulsd   %xmm15, %xmm1
    movsd   S_FL4(%rsp), %xmm0
    mulsd   %xmm13, %xmm0
    movsd   S_FR4(%rsp), %xmm15
    mulsd   %xmm12, %xmm15
    subsd   %xmm15, %xmm0
    addsd   %xmm1, %xmm0
    divsd   %xmm14, %xmm0
    movsd   %xmm0, S_F4(%rsp)
    jmp     14f
    /* hybrid: F^R = F_L (S_L > 0) */
16: movsd   S_FL0(%rsp), %xmm0
    movsd   %xmm0, S_F0(%rsp)
    movsd   S_FL1(%rsp), %xmm0
    movsd   %xmm0, S_F1(%rsp)
    movsd   S_FL2(%rsp), %xmm0
    movsd   %xmm0, S_F2(%rsp)
    movsd   S_FL3(%rsp), %xmm0
    movsd   %xmm0, S_F3(%rsp)
    movsd   S_FL4(%rsp), %xmm0
    movsd   %xmm0, S_F4(%rsp)
    jmp     14f
    /* hybrid: F^R = F_R (S_L <= 0, S_R < 0) */
17: movsd   S_FR0(%rsp), %xmm0
    movsd   %xmm0, S_F0(%rsp)
    movsd   S_FR1(%rsp), %xmm0
    movsd   %xmm0, S_F1(%rsp)
    movsd   S_FR2(%rsp), %xmm0
    movsd   %xmm0, S_F2(%rsp)
    movsd   S_FR3(%rsp), %xmm0
    movsd   %xmm0, S_F3(%rsp)
    movsd   S_FR4(%rsp), %xmm0
    movsd   %xmm0, S_F4(%rsp)

    /* ---- artificial viscosity + store face flux ----
       nu*(W_A - W_B) is added positionally to flux components 0,1,2:
       W_C = (rho_C, rho_C u_C, E^v_C) */
14: movsd   120(%rsi,%rbx), %xmm0      /* uA */
    movsd   176(%rsi,%rbx), %xmm1      /* uB */
    subsd   %xmm1, %xmm0               /* uA - uB */
    xorpd   %xmm2, %xmm2
    maxsd   %xmm2, %xmm0
    mulsd   S_CV(%rsp), %xmm0          /* nu */
    movsd   112(%rsi,%rbx), %xmm3      /* rhoA */
    movsd   168(%rsi,%rbx), %xmm4      /* rhoB */
    /* E_A = 0.5 rhoA |uA|^2 + epsA */
    movsd   120(%rsi,%rbx), %xmm5
    mulsd   %xmm5, %xmm5
    movsd   128(%rsi,%rbx), %xmm6
    mulsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    movsd   136(%rsi,%rbx), %xmm6
    mulsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    mulsd   %xmm3, %xmm5
    mulsd   LHALFC(%rip), %xmm5
    addsd   160(%rsi,%rbx), %xmm5      /* E_A */
    /* E_B = 0.5 rhoB |uB|^2 + epsB */
    movsd   176(%rsi,%rbx), %xmm6
    mulsd   %xmm6, %xmm6
    movsd   184(%rsi,%rbx), %xmm7
    mulsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm6
    movsd   192(%rsi,%rbx), %xmm7
    mulsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm6
    mulsd   %xmm4, %xmm6
    mulsd   LHALFC(%rip), %xmm6
    addsd   216(%rsi,%rbx), %xmm6      /* E_B */
    /* flux[0] = F0 + nu (rhoA - rhoB) */
    movsd   %xmm3, %xmm7
    subsd   %xmm4, %xmm7
    mulsd   %xmm0, %xmm7
    addsd   S_F0(%rsp), %xmm7
    movsd   %xmm7, (%r8)
    /* flux[1] = F1 + nu (rhoA uA - rhoB uB) */
    movsd   %xmm3, %xmm7
    mulsd   120(%rsi,%rbx), %xmm7      /* rhoA uA */
    movsd   %xmm4, %xmm8
    mulsd   176(%rsi,%rbx), %xmm8      /* rhoB uB */
    subsd   %xmm8, %xmm7
    mulsd   %xmm0, %xmm7
    addsd   S_F1(%rsp), %xmm7
    movsd   %xmm7, 8(%r8)
    /* flux[2] = F2 + nu (E_A - E_B) */
    subsd   %xmm6, %xmm5
    mulsd   %xmm0, %xmm5
    addsd   S_F2(%rsp), %xmm5
    movsd   %xmm5, 16(%r8)
    /* flux[3] = F3 unchanged */
    movsd   S_F3(%rsp), %xmm5
    movsd   %xmm5, 24(%r8)
    /* flux[4] = F4 unchanged */
    movsd   S_F4(%rsp), %xmm5
    movsd   %xmm5, 32(%r8)

    /* ---- advance to next face ---- */
    addq    $56, %rbx
    addq    $8, %r13
    addq    $40, %r8
    incq    %r14
    cmpq    %rdi, %r14
    jle     .Lloop
.Ldone:
    addq    $S_FRAMESZ, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %rbx
    ret

    .size ni_faceflux, .-ni_faceflux

    .section .rodata
    .balign 16
LABSMASK:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
LK1312:  .double 1.0833333333333333        /* 13/12 */
LK025:   .double 0.25
LC1_3:   .double 0.33333333333333331       /* 1/3 */
LC7_6:   .double 1.1666666666666667        /* 7/6 */
LC11_6:  .double 1.8333333333333333        /* 11/6 */
LC5_6:   .double 0.83333333333333337       /* 5/6 */
LC1_6:   .double 0.16666666666666666       /* 1/6 */
LK1E36:  .double 1e-36
LG1P:    .double 0.1
LG2P:    .double 0.6
LG3P:    .double 0.3
LG1M:    .double 0.3
LG2M:    .double 0.6
LG3M:    .double 0.1
LETAC:   .double 1e-99
LC085:   .double 0.85
LC010:   .double 0.09999999999999997779553950749686919152736663818359375 /* 0.85-0.75 folded */
LC075:   .double 0.75
LTWO:    .double 2.0
LHALFC:  .double 0.5
LONEC:   .double 1.0
LZEROC:  .double 0.0

    .section .note.GNU-stack,"",@progbits
