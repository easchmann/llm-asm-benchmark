```asm
    .equ L_QM2,       -48
    .equ L_QM1,       -56
    .equ L_Q0,        -64
    .equ L_Q1,        -72
    .equ L_Q2,        -80
    .equ L_F,         -88
    .equ L_B1,        -96
    .equ L_B2,       -104
    .equ L_B3,       -112
    .equ L_TAU,      -120
    .equ L_C1,       -128
    .equ L_C2,       -136
    .equ L_C3,       -144
    .equ L_A1,       -152
    .equ L_A2,       -160
    .equ L_A3,       -168
    .equ L_SUM,      -176
    .equ L_PLUS,     -184
    .equ L_MINUS,    -192
    .equ L_FARRAY,   -200
    .equ L_QPPTR,    -208
    .equ L_QMPTR,    -216

    .equ VL_BASE,    -280
    .equ VL_RHO,     -280
    .equ VL_U,       -272
    .equ VL_V,       -264
    .equ VL_W,       -256
    .equ VL_P,       -248
    .equ VL_GAMMA,   -240
    .equ VL_EPS,     -232

    .equ VR_BASE,    -344
    .equ VR_RHO,     -344
    .equ VR_U,       -336
    .equ VR_V,       -328
    .equ VR_W,       -320
    .equ VR_P,       -312
    .equ VR_GAMMA,   -304
    .equ VR_EPS,     -296

    .equ FL_BASE,    -400
    .equ FL_MASS,    -400
    .equ FL_XMOM,    -392
    .equ FL_YMOM,    -384
    .equ FL_ZMOM,    -376
    .equ FL_ENERGY,  -368

    .equ FR_BASE,    -448
    .equ FR_MASS,    -448
    .equ FR_XMOM,    -440
    .equ FR_YMOM,    -432
    .equ FR_ZMOM,    -424
    .equ FR_ENERGY,  -416

    .equ UL_BASE,    -496
    .equ UL_RHO,     -496
    .equ UL_RHOU,    -488
    .equ UL_RHOV,    -480
    .equ UL_RHOW,    -472
    .equ UL_E,       -464

    .equ UR_BASE,    -544
    .equ UR_RHO,     -544
    .equ UR_RHOU,    -536
    .equ UR_RHOV,    -528
    .equ UR_RHOW,    -520
    .equ UR_E,       -512

    .equ USTAR_BASE, -592
    .equ FRES_BASE,  -640
    .equ FRES_MASS,  -640
    .equ FRES_XMOM,  -632
    .equ FRES_YMOM,  -624
    .equ FRES_ZMOM,  -616
    .equ FRES_ENERGY,-608

    .equ L_SL,       -648
    .equ L_SR,       -656
    .equ L_QSTAR,    -664
    .equ L_PSTAR,    -672
    .equ L_HYBRID,   -680
    .equ L_H,        -688
    .equ L_SS,       -696
    .equ L_NN,       -704
    .equ L_DD,       -712
    .equ L_STATEPTR, -720
    .equ L_STAR_FPTR,-728
    .equ L_STAR_UPTR,-736
    .equ L_NU,       -744
    .equ L_CL,       -752
    .equ L_CR,       -760
    .equ L_TMP0,     -768
    .equ L_TMP1,     -776

    .text
    .globl spark_faceflux
    .type spark_faceflux, @function
spark_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $896, %rsp

    movq    %rdi, %r12              /* n */
    movq    %rsi, %r13              /* q */
    movq    %rdx, %r14              /* shock */
    movq    %r8,  %r15              /* flux */
    movq    %rcx, L_HYBRID(%rbp)

    movsd   %xmm0, %xmm8            /* tiny */
    movsd   %xmm1, %xmm9            /* smalldens */
    movsd   %xmm2, %xmm10           /* smallpres */
    movsd   %xmm3, %xmm11           /* cvisc */

    /*
       Dynamic workspace:
         ftilde:  n+4 doubles, for j = -2 .. n+1
         f:       n+2 doubles, for C = -1 .. n
         Qplus:   7*(n+2) doubles
         Qminus:  7*(n+2) doubles
    */
    movq    %r12, %rax
    shlq    $7, %rax
    addq    $512, %rax
    subq    %rax, %rsp
    andq    $-16, %rsp
    movq    %rsp, %rbx

    leaq    32(%rbx,%r12,8), %rax
    movq    %rax, L_FARRAY(%rbp)

    leaq    16(%rax,%r12,8), %rdx
    movq    %rdx, L_QPPTR(%rbp)

    movq    %r12, %rcx
    imulq   $56, %rcx, %rcx
    leaq    112(%rdx,%rcx,1), %rcx
    movq    %rcx, L_QMPTR(%rbp)

    /* Compute ftilde_j for j = -2 .. n+1. */
    leaq    112(%r13), %rsi         /* cell j=-2 */
    movq    %rbx, %rdi
    leaq    4(%r12), %r8

.Lftilde_loop:
    /* Delta p_j = abs(p_{j+1}-p_{j-1}). */
    movsd   88(%rsi), %xmm0
    subsd   -24(%rsi), %xmm0
    andpd   .LC_abs_mask(%rip), %xmm0
    movsd   %xmm0, %xmm5

    /* b_j = Delta p_j / max(eta,abs(p_{j+2}-p_{j-2})). */
    movsd   144(%rsi), %xmm1
    subsd   -80(%rsi), %xmm1
    andpd   .LC_abs_mask(%rip), %xmm1
    maxsd   .LC_eta(%rip), %xmm1
    movsd   %xmm5, %xmm2
    divsd   %xmm1, %xmm2

    /* a_j = max(0,min(1,(0.85-b_j)/0.1)). */
    movsd   .LC_f085(%rip), %xmm3
    subsd   %xmm2, %xmm3
    divsd   .LC_f01(%rip), %xmm3
    minsd   .LC_one(%rip), %xmm3
    maxsd   .LC_zero(%rip), %xmm3

    /* Z_j = Delta p_j/(gamma_j*p_j). */
    movsd   32(%rsi), %xmm1
    mulsd   40(%rsi), %xmm1
    movsd   %xmm5, %xmm4
    divsd   %xmm1, %xmm4

    movsd   .LC_f075(%rip), %xmm2
    subsd   %xmm4, %xmm2
    divsd   .LC_f05(%rip), %xmm2
    minsd   .LC_one(%rip), %xmm2

    /* The pressure-based part applies only under compression. */
    movsd   64(%rsi), %xmm0         /* u_{j+1} */
    ucomisd -48(%rsi), %xmm0        /* compare with u_{j-1} */
    jae     .Lftilde_no_compression
    maxsd   %xmm2, %xmm3
    jmp     .Lftilde_store

.Lftilde_no_compression:
    movsd   .LC_one(%rip), %xmm3

.Lftilde_store:
    movsd   %xmm3, (%rdi)
    addq    $56, %rsi
    addq    $8, %rdi
    subq    $1, %r8
    jnz     .Lftilde_loop

    /* f_C = min(ftilde_{C-1},ftilde_C,ftilde_{C+1}). */
    movq    %rbx, %rsi
    movq    L_FARRAY(%rbp), %rdi
    leaq    2(%r12), %r8

.Lflatten_loop:
    movsd   (%rsi), %xmm0
    minsd   8(%
