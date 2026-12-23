    .equ L_HYBRID,    -64
    .equ L_TINY,      -72
    .equ L_SMALLDENS, -80
    .equ L_SMALLPRES, -88
    .equ L_CVISC,     -96
    .equ L_FARRAY,   -104
    .equ L_QPPTR,    -112
    .equ L_QMPTR,    -120
    .equ L_FACECOUNT,-128
    .equ L_RAWA,     -136
    .equ L_QPA,      -144
    .equ L_QMB,      -152
    .equ L_H,        -160

    .equ VL_BASE,    -224
    .equ VL_RHO,     -224
    .equ VL_U,       -216
    .equ VL_V,       -208
    .equ VL_W,       -200
    .equ VL_P,       -192
    .equ VL_GAMMA,   -184
    .equ VL_EPS,     -176

    .equ VR_BASE,    -288
    .equ VR_RHO,     -288
    .equ VR_U,       -280
    .equ VR_V,       -272
    .equ VR_W,       -264
    .equ VR_P,       -256
    .equ VR_GAMMA,   -248
    .equ VR_EPS,     -240

    .equ FL_BASE,    -352
    .equ FL_MASS,    -352
    .equ FL_XMOM,    -344
    .equ FL_YMOM,    -336
    .equ FL_ZMOM,    -328
    .equ FL_ENERGY,  -320

    .equ FR_BASE,    -416
    .equ FR_MASS,    -416
    .equ FR_XMOM,    -408
    .equ FR_YMOM,    -400
    .equ FR_ZMOM,    -392
    .equ FR_ENERGY,  -384

    .equ UL_BASE,    -480
    .equ UL_RHO,     -480
    .equ UL_RHOU,    -472
    .equ UL_RHOV,    -464
    .equ UL_RHOW,    -456
    .equ UL_E,       -448

    .equ UR_BASE,    -544
    .equ UR_RHO,     -544
    .equ UR_RHOU,    -536
    .equ UR_RHOV,    -528
    .equ UR_RHOW,    -520
    .equ UR_E,       -512

    .equ USTAR_BASE, -608
    .equ FRES_BASE,  -672
    .equ FRES_MASS,  -672
    .equ FRES_XMOM,  -664
    .equ FRES_YMOM,  -656
    .equ FRES_ZMOM,  -648
    .equ FRES_ENERGY,-640

    .equ L_SL,       -680
    .equ L_SR,       -688
    .equ L_QSTAR,    -696
    .equ L_PSTAR,    -704
    .equ L_CL,       -712
    .equ L_CR,       -720
    .equ L_NL,       -728
    .equ L_NR,       -736
    .equ L_NU,       -744
    .equ L_DENOM,    -752
    .equ L_TMP0,     -760
    .equ L_TMP1,     -768
    .equ L_STATEPTR, -776
    .equ L_UPTR,     -784
    .equ L_FPTR,     -792
    .equ L_SIDES,    -800
    .equ L_NN,       -808
    .equ L_DD,       -816
    .equ L_RHOSTAR,  -824

    .equ L_QM2,      -832
    .equ L_QM1,      -840
    .equ L_Q0,       -848
    .equ L_Q1,       -856
    .equ L_Q2,       -864

    .equ L_PBASE,    -896
    .equ L_P1,       -896
    .equ L_P2,       -888
    .equ L_P3,       -880
    .equ L_MBASE,    -928
    .equ L_M1,       -928
    .equ L_M2,       -920
    .equ L_M3,       -912
    .equ L_BBASE,    -960
    .equ L_B1,       -960
    .equ L_B2,       -952
    .equ L_B3,       -944
    .equ L_TAU5,     -968
    .equ L_APBASE,  -1000
    .equ L_AMBASE,  -1032
    .equ L_SUMPLUS, -1040
    .equ L_SUMMINUS,-1048
    .equ L_PLUSVAL, -1056
    .equ L_MINUSVAL,-1064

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
    subq    $2048, %rsp

    movq    %rdi, %r12              /* n */
    movq    %rsi, %r13              /* q */
    movq    %rdx, %r14              /* shock */
    movq    %r8,  %r15              /* flux */
    movq    %rcx, L_HYBRID(%rbp)
    movsd   %xmm0, L_TINY(%rbp)
    movsd   %xmm1, L_SMALLDENS(%rbp)
    movsd   %xmm2, L_SMALLPRES(%rbp)
    movsd   %xmm3, L_CVISC(%rbp)

    /*
       Workspace:
         ftilde:  n+4 doubles, indexed by j=-2..n+1
         f:       n+2 doubles, indexed by C=-1..n
         Qplus:   7*(n+2) doubles
         Qminus:  7*(n+2) doubles
       Total size is 128*n+272 bytes.
    */
    movq    %r12, %rax
    shlq    $7, %rax
    addq    $320, %rax
    subq    %rax, %rsp
    andq    $-16, %rsp
    movq    %rsp, %rbx

    leaq    32(%rbx,%r12,8), %rax
    movq    %rax, L_FARRAY(%rbp)
    leaq    16(%rax,%r12,8), %rdx
    movq    %rdx, L_QPPTR(%rbp)
    movq    %r12, %rcx
    imulq   $56, %rcx, %rcx
    leaq    112(%rdx,%rcx), %rcx
    movq    %rcx, L_QMPTR(%rbp)

    /* Pressure flattening coefficients ftilde_j, j=-2..n+1. */
    leaq    112(%r13), %rsi         /* cell -2 */
    movq    %rbx, %rdi
    leaq    4(%r12), %r8
.Lftilde_loop:
    movsd   88(%rsi), %xmm0         /* p_{j+1} */
    subsd   -24(%rsi), %xmm0        /* p_{j-1} */
    andpd   .LC_abs(%rip), %xmm0
    movsd   %xmm0, %xmm5            /* Delta p_j */

    movsd   144(%rsi), %xmm1        /* p_{j+2} */
    subsd   -80(%rsi), %xmm1        /* p_{j-2} */
    andpd   .LC_abs(%rip), %xmm1
    maxsd   .LC_eta(%rip), %xmm1
    movsd   %xmm5, %xmm2
    divsd   %xmm1, %xmm2            /* b_j */

    movsd   .LC_085(%rip), %xmm3
    subsd   %xmm2, %xmm3
    divsd   .LC_01(%rip), %xmm3
    minsd   .LC_one(%rip), %xmm3
    maxsd   .LC_zero(%rip), %xmm3   /* a_j */

    movsd   32(%rsi), %xmm1         /* p_j */
    mulsd   40(%rsi), %xmm1         /* gamma_j */
    movsd   %xmm5, %xmm4
    divsd   %xmm1, %xmm4            /* Z_j */
    movsd   .LC_075(%rip), %xmm2
    subsd   %xmm4, %xmm2
    divsd   .LC_05(%rip), %xmm2
    minsd   .LC_one(%rip), %xmm2

    movsd   64(%rsi), %xmm0         /* u_{j+1} */
    ucomisd -48(%rsi), %xmm0        /* u_{j-1} */
    jae     .Lftilde_one
    maxsd   %xmm2, %xmm3
    jmp     .Lftilde_store
.Lftilde_one:
    movsd   .LC_one(%rip), %xmm3
.Lftilde_store:
    movsd   %xmm3, (%rdi)
    addq    $56, %rsi
    addq    $8, %rdi
    subq    $1, %r8
    jnz     .Lftilde_loop

    /* f_C = min(ftilde_{C-1}, ftilde_C, ftilde_{C+1}). */
    movq    %rbx, %rsi
    movq    L_FARRAY(%rbp), %rdi
    leaq    2(%r12), %r8
.Lflatten_loop:
    movsd   (%rsi), %xmm0
    minsd   8(%rsi), %xmm0
    minsd   16(%rsi), %xmm0
    movsd   %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    subq    $1, %r8
    jnz     .Lflatten_loop

    /* WENO5 reconstruction for C=-1..n and all seven variables. */
    leaq    56(%r13), %rsi          /* cell C-2, initially cell -3 */
    movq    L_QPPTR(%rbp), %rdi
    movq    L_QMPTR(%rbp), %rdx
    movq    L_FARRAY(%rbp), %r10
    leaq    2(%r12), %r9
.Lrecon_cell_loop:
    movl    $7, %r8d
.Lrecon_var_loop:
    movsd   0(%rsi), %xmm0
    movsd   %xmm0, L_QM2(%rbp)
    movsd   56(%rsi), %xmm0
    movsd   %xmm0, L_QM1(%rbp)
    movsd   112(%rsi), %xmm0
    movsd   %xmm0, L_Q0(%rbp)
    movsd   168(%rsi), %xmm0
    movsd   %xmm0, L_Q1(%rbp)
    movsd   224(%rsi), %xmm0
    movsd   %xmm0, L_Q2(%rbp)

    /* P1 = (1/3)q_-2 - (7/6)q_-1 + (11/6)q_0. */
    movsd   L_QM2(%rbp), %xmm0
    mulsd   .LC_third(%rip), %xmm0
    movsd   L_QM1(%rbp), %xmm1
    mulsd   .LC_7over6(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   L_Q0(%rbp), %xmm1
    mulsd   .LC_11over6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, L_P1(%rbp)

    /* P2 = -(1/6)q_-1 + (5/6)q_0 + (1/3)q_1. */
    movsd   L_Q0(%rbp), %xmm0
    mulsd   .LC_5over6(%rip), %xmm0
    movsd   L_QM1(%rbp), %xmm1
    mulsd   .LC_1over6(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   L_Q1(%rbp), %xmm1
    mulsd   .LC_third(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, L_P2(%rbp)

    /* P3 = (1/3)q_0 + (5/6)q_1 - (1/6)q_2. */
    movsd   L_Q0(%rbp), %xmm0
    mulsd   .LC_third(%rip), %xmm0
    movsd   L_Q1(%rbp), %xmm1
    mulsd   .LC_5over6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   L_Q2(%rbp), %xmm1
    mulsd   .LC_1over6(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, L_P3(%rbp)

    /* M1 = -(1/6)q_-2 + (5/6)q_-1 + (1/3)q_0. */
    movsd   L_QM1(%rbp), %xmm0
    mulsd   .LC_5over6(%rip), %xmm0
    movsd   L_QM2(%rbp), %xmm1
    mulsd   .LC_1over6(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   L_Q0(%rbp), %xmm1
    mulsd   .LC_third(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, L_M1(%rbp)

    /* M2 = (1/3)q_-1 + (5/6)q_0 - (1/6)q_1. */
    movsd   L_QM1(%rbp), %xmm0
    mulsd   .LC_third(%rip), %xmm0
    movsd   L_Q0(%rbp), %xmm1
    mulsd   .LC_5over6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   L_Q1(%rbp), %xmm1
    mulsd   .LC_1over6(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, L_M2(%rbp)

    /* M3 = (11/6)q_0 - (7/6)q_1 + (1/3)q_2. */
    movsd   L_Q0(%rbp), %xmm0
    mulsd   .LC_11over6(%rip), %xmm0
    movsd   L_Q1(%rbp), %xmm1
    mulsd   .LC_7over6(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   L_Q2(%rbp), %xmm1
    mulsd   .LC_third(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, L_M3(%rbp)

    /* beta1. */
    movsd   L_QM1(%rbp), %xmm0
    addsd   %xmm0, %xmm0
    movsd   L_QM2(%rbp), %xmm1
    subsd   %xmm0, %xmm1
    addsd   L_Q0(%rbp), %xmm1
    movsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm2
    mulsd   .LC_13over12(%rip), %xmm2

    movsd   L_QM1(%rbp), %xmm0
    mulsd   .LC_four(%rip), %xmm0
    movsd   L_QM2(%rbp), %xmm1
    subsd   %xmm0, %xmm1
    movsd   L_Q0(%rbp), %xmm0
    mulsd   .LC_three(%rip), %xmm0
    addsd   %xmm0, %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   .LC_quarter(%rip), %xmm1
    addsd   %xmm1, %xmm2
    movsd   %xmm2, L_B1(%rbp)

    /* beta2. */
    movsd   L_Q0(%rbp), %xmm0
    addsd   %xmm0, %xmm0
    movsd   L_QM1(%rbp), %xmm1
    subsd   %xmm0, %xmm1
    addsd   L_Q1(%rbp), %xmm1
    movsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm2
    mulsd   .LC_13over12(%rip), %xmm2
    movsd   L_QM1(%rbp), %xmm1
    subsd   L_Q1(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   .LC_quarter(%rip), %xmm1
    addsd   %xmm1, %xmm2
    movsd   %xmm2, L_B2(%rbp)

    /* beta3. */
    movsd   L_Q1(%rbp), %xmm0
    addsd   %xmm0, %xmm0
    movsd   L_Q0(%rbp), %xmm1
    subsd   %xmm0, %xmm1
    addsd   L_Q2(%rbp), %xmm1
    movsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm2
    mulsd   .LC_13over12(%rip), %xmm2

    movsd   L_Q1(%rbp), %xmm0
    mulsd   .LC_four(%rip), %xmm0
    movsd   L_Q0(%rbp), %xmm1
    mulsd   .LC_three(%rip), %xmm1
    subsd   %xmm0, %xmm1
    addsd   L_Q2(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   .LC_quarter(%rip), %xmm1
    addsd   %xmm1, %xmm2
    movsd   %xmm2, L_B3(%rbp)

    movsd   L_B1(%rbp), %xmm0
    subsd   L_B3(%rbp), %xmm0
    andpd   .LC_abs(%rip), %xmm0
    movsd   %xmm0, L_TAU5(%rbp)

    /* alpha_k = g_k * (1 + tau5/(beta_k+1e-36)). */
    leaq    .LC_gplus(%rip), %r11
    leaq    .LC_gminus(%rip), %rax
    xorpd   %xmm6, %xmm6            /* sum alpha+ */
    xorpd   %xmm7, %xmm7            /* sum alpha- */
    xorl    %ecx, %ecx
.Lalpha_loop:
    movsd   L_BBASE(%rbp,%rcx), %xmm0
    addsd   .LC_beta_eps(%rip), %xmm0
    movsd   L_TAU5(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   .LC_one(%rip), %xmm1

    movsd   %xmm1, %xmm2
    mulsd   (%r11,%rcx), %xmm2
    movsd   %xmm2, L_APBASE(%rbp,%rcx)
    addsd   %xmm2, %xmm6

    mulsd   (%rax,%rcx), %xmm1
    movsd   %xmm1, L_AMBASE(%rbp,%rcx)
    addsd   %xmm1, %xmm7

    addq    $8, %rcx
    cmpq    $24, %rcx
    jne     .Lalpha_loop
    movsd   %xmm6, L_SUMPLUS(%rbp)
    movsd   %xmm7, L_SUMMINUS(%rbp)

    /* Weighted candidate sums, followed by normalization. */
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    xorl    %ecx, %ecx
.Lweight_loop:
    movsd   L_APBASE(%rbp,%rcx), %xmm2
    mulsd   L_PBASE(%rbp,%rcx), %xmm2
    addsd   %xmm2, %xmm0
    movsd   L_AMBASE(%rbp,%rcx), %xmm2
    mulsd   L_MBASE(%rbp,%rcx), %xmm2
    addsd   %xmm2, %xmm1
    addq    $8, %rcx
    cmpq    $24, %rcx
    jne     .Lweight_loop
    divsd   L_SUMPLUS(%rbp), %xmm0
    divsd   L_SUMMINUS(%rbp), %xmm1
    movsd   %xmm0, L_PLUSVAL(%rbp)
    movsd   %xmm1, L_MINUSVAL(%rbp)

    /* Blend the WENO states with q_0 using f_C. */
    movsd   (%r10), %xmm2
    subsd   L_Q0(%rbp), %xmm0
    mulsd   %xmm2, %xmm0
    addsd   L_Q0(%rbp), %xmm0
    movsd   %xmm0, L_PLUSVAL(%rbp)
    subsd   L_Q0(%rbp), %xmm1
    mulsd   %xmm2, %xmm1
    addsd   L_Q0(%rbp), %xmm1
    movsd   %xmm1, L_MINUSVAL(%rbp)

    /* Monotonicity safeguard. */
    subsd   L_Q0(%rbp), %xmm0
    movsd   L_Q0(%rbp), %xmm3
    subsd   %xmm1, %xmm3
    mulsd   %xmm3, %xmm0
    xorpd   %xmm4, %xmm4
    ucomisd %xmm0, %xmm4            /* compare zero with product */
    jae     .Lrecon_fallback

    movsd   L_PLUSVAL(%rbp), %xmm0
    movsd   %xmm0, (%rdi)
    movsd   L_MINUSVAL(%rbp), %xmm0
    movsd   %xmm0, (%rdx)
    jmp     .Lrecon_next_var
.Lrecon_fallback:
    movsd   L_Q0(%rbp), %xmm0
    movsd   %xmm0, (%rdi)
    movsd   %xmm0, (%rdx)
.Lrecon_next_var:
    addq    $8, %rdi
    addq    $8, %rdx
    subq    $1, %r8
    jnz     .Lrecon_var_loop

    addq    $56, %rsi
    addq    $8, %r10
    subq    $1, %r9
    jnz     .Lrecon_cell_loop

    /* Initial face pointers: face zero has A=cell -1 and B=cell 0. */
    leaq    168(%r13), %rax
    movq    %rax, L_RAWA(%rbp)
    movq    L_QPPTR(%rbp), %rax
    movq    %rax, L_QPA(%rbp)
    movq    L_QMPTR(%rbp), %rax
    addq    $56, %rax
    movq    %rax, L_QMB(%rbp)
    leaq    1(%r12), %rax
    movq    %rax, L_FACECOUNT(%rbp)

.Lface_loop:
    movq    (%r14), %rax
    orq     8(%r14), %rax
    testq   %rax, %rax
    setne   %al
    movzbl  %al, %eax
    movq    %rax, L_H(%rbp)

    /* Left state Q+_A, with density and pressure floors. */
    movq    L_QPA(%rbp), %rsi
    movsd   0(%rsi), %xmm0
    maxsd   L_SMALLDENS(%rbp), %xmm0
    movsd   %xmm0, VL_RHO(%rbp)
    movsd   8(%rsi), %xmm0
    movsd   %xmm0, VL_U(%rbp)
    movsd   16(%rsi), %xmm0
    movsd   %xmm0, VL_V(%rbp)
    movsd   24(%rsi), %xmm0
    movsd   %xmm0, VL_W(%rbp)
    movsd   32(%rsi), %xmm0
    maxsd   L_SMALLPRES(%rbp), %xmm0
    movsd   %xmm0, VL_P(%rbp)
    movsd   40(%rsi), %xmm0
    movsd   %xmm0, VL_GAMMA(%rbp)
    movsd   48(%rsi), %xmm0
    movsd   %xmm0, VL_EPS(%rbp)

    /* Right state Q-_B, with density and pressure floors. */
    movq    L_QMB(%rbp), %rsi
    movsd   0(%rsi), %xmm0
    maxsd   L_SMALLDENS(%rbp), %xmm0
    movsd   %xmm0, VR_RHO(%rbp)
    movsd   8(%rsi), %xmm0
    movsd   %xmm0, VR_U(%rbp)
    movsd   16(%rsi), %xmm0
    movsd   %xmm0, VR_V(%rbp)
    movsd   24(%rsi), %xmm0
    movsd   %xmm0, VR_W(%rbp)
    movsd   32(%rsi), %xmm0
    maxsd   L_SMALLPRES(%rbp), %xmm0
    movsd   %xmm0, VR_P(%rbp)
    movsd   40(%rsi), %xmm0
    movsd   %xmm0, VR_GAMMA(%rbp)
    movsd   48(%rsi), %xmm0
    movsd   %xmm0, VR_EPS(%rbp)

    /* Vacuum/small-state test on both sides. */
    xorpd   %xmm1, %xmm1
    movsd   VL_RHO(%rbp), %xmm0
    ucomisd %xmm1, %xmm0
    jbe     .Lcheck_vr_rho
    ucomisd L_TINY(%rbp), %xmm0
    jb      .Lzero_riemann
.Lcheck_vr_rho:
    movsd   VR_RHO(%rbp), %xmm0
    ucomisd %xmm1, %xmm0
    jbe     .Lcheck_vl_p
    ucomisd L_TINY(%rbp), %xmm0
    jb      .Lzero_riemann
.Lcheck_vl_p:
    movsd   VL_P(%rbp), %xmm0
    ucomisd %xmm1, %xmm0
    jbe     .Lcheck_vr_p
    ucomisd L_TINY(%rbp), %xmm0
    jb      .Lzero_riemann
.Lcheck_vr_p:
    movsd   VR_P(%rbp), %xmm0
    ucomisd %xmm1, %xmm0
    jbe     .Lbuild_riemann
    ucomisd L_TINY(%rbp), %xmm0
    jb      .Lzero_riemann

.Lbuild_riemann:
    /* Sound speeds and wave-speed estimates. */
    movsd   VL_GAMMA(%rbp), %xmm0
    mulsd   VL_P(%rbp), %xmm0
    divsd   VL_RHO(%rbp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, L_CL(%rbp)
    movsd   VR_GAMMA(%rbp), %xmm0
    mulsd   VR_P(%rbp), %xmm0
    divsd   VR_RHO(%rbp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, L_CR(%rbp)

    movsd   VL_U(%rbp), %xmm0
    subsd   L_CL(%rbp), %xmm0
    movsd   VR_U(%rbp), %xmm1
    subsd   L_CR(%rbp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, L_SL(%rbp)
    movsd   VL_U(%rbp), %xmm0
    addsd   L_CL(%rbp), %xmm0
    movsd   VR_U(%rbp), %xmm1
    addsd   L_CR(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, L_SR(%rbp)

    /* Conserved left state and its physical flux. */
    movsd   VL_RHO(%rbp), %xmm0
    movsd   %xmm0, UL_RHO(%rbp)
    movsd   VL_U(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, UL_RHOU(%rbp)
    movsd   %xmm1, FL_MASS(%rbp)
    movsd   VL_V(%rbp), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, UL_RHOV(%rbp)
    movsd   VL_W(%rbp), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, UL_RHOW(%rbp)

    movsd   VL_U(%rbp), %xmm2
    mulsd   %xmm2, %xmm2
    movsd   VL_V(%rbp), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    movsd   VL_W(%rbp), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    mulsd   %xmm0, %xmm2
    mulsd   .LC_half(%rip), %xmm2
    addsd   VL_EPS(%rbp), %xmm2
    movsd   %xmm2, UL_E(%rbp)

    movsd   UL_RHOU(%rbp), %xmm0
    mulsd   VL_U(%rbp), %xmm0
    addsd   VL_P(%rbp), %xmm0
    movsd   %xmm0, FL_XMOM(%rbp)
    movsd   UL_RHOU(%rbp), %xmm0
    mulsd   VL_V(%rbp), %xmm0
    movsd   %xmm0, FL_YMOM(%rbp)
    movsd   UL_RHOU(%rbp), %xmm0
    mulsd   VL_W(%rbp), %xmm0
    movsd   %xmm0, FL_ZMOM(%rbp)
    movsd   UL_E(%rbp), %xmm0
    addsd   VL_P(%rbp), %xmm0
    mulsd   VL_U(%rbp), %xmm0
    movsd   %xmm0, FL_ENERGY(%rbp)

    /* Conserved right state and its physical flux. */
    movsd   VR_RHO(%rbp), %xmm0
    movsd   %xmm0, UR_RHO(%rbp)
    movsd   VR_U(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, UR_RHOU(%rbp)
    movsd   %xmm1, FR_MASS(%rbp)
    movsd   VR_V(%rbp), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, UR_RHOV(%rbp)
    movsd   VR_W(%rbp), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, UR_RHOW(%rbp)

    movsd   VR_U(%rbp), %xmm2
    mulsd   %xmm2, %xmm2
    movsd   VR_V(%rbp), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    movsd   VR_W(%rbp), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    mulsd   %xmm0, %xmm2
    mulsd   .LC_half(%rip), %xmm2
    addsd   VR_EPS(%rbp), %xmm2
    movsd   %xmm2, UR_E(%rbp)

    movsd   UR_RHOU(%rbp), %xmm0
    mulsd   VR_U(%rbp), %xmm0
    addsd   VR_P(%rbp), %xmm0
    movsd   %xmm0, FR_XMOM(%rbp)
    movsd   UR_RHOU(%rbp), %xmm0
    mulsd   VR_V(%rbp), %xmm0
    movsd   %xmm0, FR_YMOM(%rbp)
    movsd   UR_RHOU(%rbp), %xmm0
    mulsd   VR_W(%rbp), %xmm0
    movsd   %xmm0, FR_ZMOM(%rbp)
    movsd   UR_E(%rbp), %xmm0
    addsd   VR_P(%rbp), %xmm0
    mulsd   VR_U(%rbp), %xmm0
    movsd   %xmm0, FR_ENERGY(%rbp)

    cmpq    $0, L_HYBRID(%rbp)
    je      .Lhllc_entry
    cmpq    $0, L_H(%rbp)
    je      .Lhllc_entry

    /* Hybrid mode replaces HLLC by HLL at marked shocks. */
    xorpd   %xmm1, %xmm1
    movsd   L_SL(%rbp), %xmm0
    ucomisd %xmm1, %xmm0
    ja      .Lcopy_fl
    movsd   L_SR(%rbp), %xmm0
    ucomisd %xmm1, %xmm0
    jb      .Lcopy_fr

    movsd   L_SR(%rbp), %xmm0
    subsd   L_SL(%rbp), %xmm0
    movsd   %xmm0, L_DENOM(%rbp)
    movsd   L_SR(%rbp), %xmm0
    mulsd   L_SL(%rbp), %xmm0
    movsd   %xmm0, L_TMP0(%rbp)
    xorl    %ecx, %ecx
.Lhll_loop:
    movsd   L_SR(%rbp), %xmm0
    mulsd   FL_BASE(%rbp,%rcx), %xmm0
    movsd   L_SL(%rbp), %xmm1
    mulsd   FR_BASE(%rbp,%rcx), %xmm1
    subsd   %xmm1, %xmm0
    movsd   UR_BASE(%rbp,%rcx), %xmm1
    subsd   UL_BASE(%rbp,%rcx), %xmm1
    mulsd   L_TMP0(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    divsd   L_DENOM(%rbp), %xmm0
    movsd   %xmm0, FRES_BASE(%rbp,%rcx)
    addq    $8, %rcx
    cmpq    $40, %rcx
    jne     .Lhll_loop
    jmp     .Lviscosity

.Lhllc_entry:
    xorpd   %xmm1, %xmm1
    movsd   L_SL(%rbp), %xmm0
    ucomisd %xmm1, %xmm0
    jae     .Lcopy_fl

    /* HLLC contact speed q*. */
    movsd   L_SR(%rbp), %xmm0
    subsd   VR_U(%rbp), %xmm0
    movsd   %xmm0, L_NR(%rbp)
    movsd   L_SL(%rbp), %xmm1
    subsd   VL_U(%rbp), %xmm1
    movsd   %xmm1, L_NL(%rbp)

    movsd   UR_RHOU(%rbp), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   UL_RHOU(%rbp), %xmm3
    mulsd   %xmm1, %xmm3
    subsd   %xmm3, %xmm2
    addsd   VL_P(%rbp), %xmm2
    subsd   VR_P(%rbp), %xmm2

    movsd   VR_RHO(%rbp), %xmm3
    mulsd   %xmm0, %xmm3
    movsd   VL_RHO(%rbp), %xmm4
    mulsd   %xmm1, %xmm4
    subsd   %xmm4, %xmm3
    divsd   %xmm3, %xmm2
    movsd   %xmm2, L_QSTAR(%rbp)

    movsd   VL_RHO(%rbp), %xmm0
    mulsd   L_NL(%rbp), %xmm0
    movsd   L_QSTAR(%rbp), %xmm1
    subsd   VL_U(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   VL_P(%rbp), %xmm0
    movsd   %xmm0, L_PSTAR(%rbp)

    xorpd   %xmm1, %xmm1
    movsd   L_QSTAR(%rbp), %xmm0
    ucomisd %xmm1, %xmm0
    jae     .Lstar_left
    movsd   L_SR(%rbp), %xmm0
    ucomisd %xmm1, %xmm0
    jae     .Lstar_right
    jmp     .Lcopy_fr

.Lstar_left:
    leaq    VL_BASE(%rbp), %rax
    movq    %rax, L_STATEPTR(%rbp)
    leaq    UL_BASE(%rbp), %rax
    movq    %rax, L_UPTR(%rbp)
    leaq    FL_BASE(%rbp), %rax
    movq    %rax, L_FPTR(%rbp)
    movsd   L_SL(%rbp), %xmm0
    movsd   %xmm0, L_SIDES(%rbp)
    movsd   L_NL(%rbp), %xmm0
    movsd   %xmm0, L_NN(%rbp)
    jmp     .Lstar_common

.Lstar_right:
    leaq    VR_BASE(%rbp), %rax
    movq    %rax, L_STATEPTR(%rbp)
    leaq    UR_BASE(%rbp), %rax
    movq    %rax, L_UPTR(%rbp)
    leaq    FR_BASE(%rbp), %rax
    movq    %rax, L_FPTR(%rbp)
    movsd   L_SR(%rbp), %xmm0
    movsd   %xmm0, L_SIDES(%rbp)
    movsd   L_NR(%rbp), %xmm0
    movsd   %xmm0, L_NN(%rbp)

.Lstar_common:
    movq    L_STATEPTR(%rbp), %rsi
    movsd   L_SIDES(%rbp), %xmm0
    subsd   L_QSTAR(%rbp), %xmm0
    movsd   %xmm0, L_DD(%rbp)       /* D_s */

    movsd   0(%rsi), %xmm1          /* rho_s */
    mulsd   L_NN(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, L_RHOSTAR(%rbp)
    movsd   %xmm1, USTAR_BASE(%rbp)
    mulsd   L_QSTAR(%rbp), %xmm1
    movsd   %xmm1, USTAR_BASE+8(%rbp)

    movsd   L_RHOSTAR(%rbp), %xmm1
    mulsd   16(%rsi), %xmm1
    movsd   %xmm1, USTAR_BASE+16(%rbp)
    movsd   L_RHOSTAR(%rbp), %xmm1
    mulsd   24(%rsi), %xmm1
    movsd   %xmm1, USTAR_BASE+24(%rbp)

    movq    L_UPTR(%rbp), %rdx
    movsd   32(%rdx), %xmm0         /* E_s */
    mulsd   L_NN(%rbp), %xmm0
    movsd   L_PSTAR(%rbp), %xmm1
    mulsd   L_QSTAR(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   32(%rsi), %xmm1         /* p_s */
    mulsd   8(%rsi), %xmm1          /* u_s */
    subsd   %xmm1, %xmm0
    divsd   L_DD(%rbp), %xmm0
    movsd   %xmm0, USTAR_BASE+32(%rbp)

    /* F_s + S_s (U*_s-U_s). */
    movq    L_FPTR(%rbp), %rdi
    xorl    %ecx, %ecx
.Lstar_flux_loop:
    movsd   USTAR_BASE(%rbp,%rcx), %xmm0
    subsd   (%rdx,%rcx), %xmm0
    mulsd   L_SIDES(%rbp), %xmm0
    addsd   (%rdi,%rcx), %xmm0
    movsd   %xmm0, FRES_BASE(%rbp,%rcx)
    addq    $8, %rcx
    cmpq    $40, %rcx
    jne     .Lstar_flux_loop
    jmp     .Lviscosity

.Lcopy_fl:
    leaq    FL_BASE(%rbp), %rsi
    jmp     .Lcopy_riemann_flux
.Lcopy_fr:
    leaq    FR_BASE(%rbp), %rsi
.Lcopy_riemann_flux:
    movsd   0(%rsi), %xmm0
    movsd   %xmm0, FRES_MASS(%rbp)
    movsd   8(%rsi), %xmm0
    movsd   %xmm0, FRES_XMOM(%rbp)
    movsd   16(%rsi), %xmm0
    movsd   %xmm0, FRES_YMOM(%rbp)
    movsd   24(%rsi), %xmm0
    movsd   %xmm0, FRES_ZMOM(%rbp)
    movsd   32(%rsi), %xmm0
    movsd   %xmm0, FRES_ENERGY(%rbp)
    jmp     .Lviscosity

.Lzero_riemann:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, FRES_MASS(%rbp)
    movsd   %xmm0, FRES_XMOM(%rbp)
    movsd   %xmm0, FRES_YMOM(%rbp)
    movsd   %xmm0, FRES_ZMOM(%rbp)
    movsd   %xmm0, FRES_ENERGY(%rbp)

.Lviscosity:
    /* nu = cvisc * max(u_A-u_B,0), using unreconstructed cells. */
    movq    L_RAWA(%rbp), %rsi
    leaq    56(%rsi), %rdx
    movsd   8(%rsi), %xmm0
    subsd   8(%rdx), %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    mulsd   L_CVISC(%rbp), %xmm0
    movsd   %xmm0, L_NU(%rbp)

    /* Mass component: nu * (rho_A-rho_B). */
    movsd   0(%rsi), %xmm1
    subsd   0(%rdx), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   FRES_MASS(%rbp), %xmm1
    movsd   %xmm1, FRES_MASS(%rbp)

    /* X-momentum component: nu * (rho_A*u_A-rho_B*u_B). */
    movsd   0(%rsi), %xmm1
    mulsd   8(%rsi), %xmm1
    movsd   0(%rdx), %xmm2
    mulsd   8(%rdx), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    addsd   FRES_XMOM(%rbp), %xmm1
    movsd   %xmm1, FRES_XMOM(%rbp)

    /* Total energies of the two unreconstructed cells. */
    movsd   8(%rsi), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   16(%rsi), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   24(%rsi), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    mulsd   0(%rsi), %xmm1
    mulsd   .LC_half(%rip), %xmm1
    addsd   48(%rsi), %xmm1
    movsd   %xmm1, L_TMP0(%rbp)

    movsd   8(%rdx), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   16(%rdx), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   24(%rdx), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    mulsd   0(%rdx), %xmm1
    mulsd   .LC_half(%rip), %xmm1
    addsd   48(%rdx), %xmm1

    movsd   L_TMP0(%rbp), %xmm2
    subsd   %xmm1, %xmm2
    mulsd   L_NU(%rbp), %xmm2
    addsd   FRES_ENERGY(%rbp), %xmm2
    movsd   %xmm2, FRES_ENERGY(%rbp)

    /* Store the five-component face flux. */
    movsd   FRES_MASS(%rbp), %xmm0
    movsd   %xmm0, 0(%r15)
    movsd   FRES_XMOM(%rbp), %xmm0
    movsd   %xmm0, 8(%r15)
    movsd   FRES_YMOM(%rbp), %xmm0
    movsd   %xmm0, 16(%r15)
    movsd   FRES_ZMOM(%rbp), %xmm0
    movsd   %xmm0, 24(%r15)
    movsd   FRES_ENERGY(%rbp), %xmm0
    movsd   %xmm0, 32(%r15)

    movq    L_RAWA(%rbp), %rax
    addq    $56, %rax
    movq    %rax, L_RAWA(%rbp)
    movq    L_QPA(%rbp), %rax
    addq    $56, %rax
    movq    %rax, L_QPA(%rbp)
    movq    L_QMB(%rbp), %rax
    addq    $56, %rax
    movq    %rax, L_QMB(%rbp)
    addq    $8, %r14
    addq    $40, %r15
    subq    $1, L_FACECOUNT(%rbp)
    jnz     .Lface_loop

    leaq    -40(%rbp), %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size spark_faceflux, .-spark_faceflux

    .section .rodata
    .align 16
.LC_abs:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.LC_gplus:
    .double 0.1, 0.6, 0.3
.LC_gminus:
    .double 0.3, 0.6, 0.1
.LC_zero:
    .double 0.0
.LC_one:
    .double 1.0
.LC_eta:
    .double 1.0e-99
.LC_beta_eps:
    .double 1.0e-36
.LC_085:
    .double 0.85
.LC_075:
    .double 0.75
.LC_01:
    .double 0.1
.LC_05:
    .double 0.5
.LC_half:
    .double 0.5
.LC_quarter:
    .double 0.25
.LC_third:
    .double 0.333333333333333333333333333333333333
.LC_1over6:
    .double 0.166666666666666666666666666666666667
.LC_5over6:
    .double 0.833333333333333333333333333333333333
.LC_7over6:
    .double 1.166666666666666666666666666666666667
.LC_11over6:
    .double 1.833333333333333333333333333333333333
.LC_13over12:
    .double 1.083333333333333333333333333333333333
.LC_three:
    .double 3.0
.LC_four:
    .double 4.0
