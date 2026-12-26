/* spark_faceflux: x86-64 SysV, SSE2 scalar implementation
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                     double tiny, double smalldens, double smallpres,
 *                     double cvisc, double *flux)
 * call-id: 277189
 */

/* ---------------- stack frame layout (offsets from %rbp) ---------------- */
    .set L_TINY,   -64
    .set L_SMALLD, -72
    .set L_SMALLP, -80
    .set L_CVISC,  -88
    .set L_DEN,    -96          /* 0.85 - 0.75 */
    .set L_FC,     -104         /* flattening factor of current cell */
    .set L_T0,     -112
    .set L_T1,     -120
    .set L_T2,     -128
    .set L_PLUSA,  -192         /* 7 doubles : q+ of cell A = f-1        */
    .set L_MINUSB, -248         /* 7 doubles : q- of cell B = f          */
    .set L_PLUSB,  -304         /* 7 doubles : q+ of cell B = f          */
    .set L_FL,     -352         /* 5 doubles */
    .set L_FR,     -392
    .set L_UL,     -432
    .set L_UR,     -472
    .set L_USL,    -512
    .set L_USR,    -552
    .set L_SL,     -560
    .set L_SR,     -568
    .set L_QS,     -576
    .set L_PS,     -584
    .set L_RES,    -624         /* 5 doubles : Riemann flux */
    .set L_T3,     -632
    .set L_T4,     -640
    .set L_T5,     -648
    .set L_T6,     -656
    .set L_T7,     -664
    .set L_T8,     -672
    .set L_SHOCKP, -680
    .set L_HYB,    -688
    .set L_QBASE,  -696
    .set L_NN,     -704
    .set L_W0,     -768
    .set L_W1,     -760
    .set L_W2,     -752
    .set L_W3,     -744
    .set L_W4,     -736
    .set L_W5,     -728
    .set L_W6,     -720
    .set L_W7,     -712
    .set K13_12,   -808
    .set K1_3,     -816
    .set K7_6,     -824
    .set K11_6,    -832
    .set K1_6,     -840
    .set K5_6,     -848

/* ---------------- helper macros ---------------- */

/* copy 5 doubles from \s (rbp-relative) to L_RES */
    .macro CP5 s
    movsd   \s+0(%rbp), %xmm0
    movsd   %xmm0, L_RES+0(%rbp)
    movsd   \s+8(%rbp), %xmm0
    movsd   %xmm0, L_RES+8(%rbp)
    movsd   \s+16(%rbp), %xmm0
    movsd   %xmm0, L_RES+16(%rbp)
    movsd   \s+24(%rbp), %xmm0
    movsd   %xmm0, L_RES+24(%rbp)
    movsd   \s+32(%rbp), %xmm0
    movsd   %xmm0, L_RES+32(%rbp)
    .endm

/* L_RES = \F + xmm7 * ( \Us - \U )  (5 components) */
    .macro COMB5 F, Us, U
    movsd   \Us+0(%rbp), %xmm0
    subsd   \U+0(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   \F+0(%rbp), %xmm0
    movsd   %xmm0, L_RES+0(%rbp)
    movsd   \Us+8(%rbp), %xmm0
    subsd   \U+8(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   \F+8(%rbp), %xmm0
    movsd   %xmm0, L_RES+8(%rbp)
    movsd   \Us+16(%rbp), %xmm0
    subsd   \U+16(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   \F+16(%rbp), %xmm0
    movsd   %xmm0, L_RES+16(%rbp)
    movsd   \Us+24(%rbp), %xmm0
    subsd   \U+24(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   \F+24(%rbp), %xmm0
    movsd   %xmm0, L_RES+24(%rbp)
    movsd   \Us+32(%rbp), %xmm0
    subsd   \U+32(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   \F+32(%rbp), %xmm0
    movsd   %xmm0, L_RES+32(%rbp)
    .endm

/* build conserved state \U, physical flux \F, energy -> \EE, rho*u -> \MM
   from the 7-component primitive state at \V (rbp-relative) */
    .macro STATE V, U, F, EE, MM
    movsd   \V+8(%rbp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   \V+16(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   \V+24(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0            /* |u|^2 */
    mulsd   \V+0(%rbp), %xmm0
    mulsd   .LC_half(%rip), %xmm0
    addsd   \V+48(%rbp), %xmm0      /* E */
    movsd   %xmm0, \EE(%rbp)
    movsd   \V+0(%rbp), %xmm1       /* rho */
    movsd   %xmm1, \U+0(%rbp)
    movsd   %xmm1, %xmm2
    mulsd   \V+8(%rbp), %xmm2       /* m = rho*u */
    movsd   %xmm2, \U+8(%rbp)
    movsd   %xmm2, \MM(%rbp)
    movsd   %xmm1, %xmm3
    mulsd   \V+16(%rbp), %xmm3
    movsd   %xmm3, \U+16(%rbp)
    movsd   %xmm1, %xmm4
    mulsd   \V+24(%rbp), %xmm4
    movsd   %xmm4, \U+24(%rbp)
    movsd   %xmm0, \U+32(%rbp)
    movsd   %xmm2, \F+0(%rbp)
    movsd   %xmm2, %xmm5
    mulsd   \V+8(%rbp), %xmm5
    addsd   \V+32(%rbp), %xmm5
    movsd   %xmm5, \F+8(%rbp)
    movsd   %xmm2, %xmm5
    mulsd   \V+16(%rbp), %xmm5
    movsd   %xmm5, \F+16(%rbp)
    movsd   %xmm2, %xmm5
    mulsd   \V+24(%rbp), %xmm5
    movsd   %xmm5, \F+24(%rbp)
    movsd   %xmm0, %xmm5
    addsd   \V+32(%rbp), %xmm5
    mulsd   \V+8(%rbp), %xmm5
    movsd   %xmm5, \F+32(%rbp)
    .endm

/* copy the 7 reconstructed plus-values of cell B into the A slot */
    .macro CPPLUS
    movsd   L_PLUSB+0(%rbp), %xmm0
    movsd   %xmm0, L_PLUSA+0(%rbp)
    movsd   L_PLUSB+8(%rbp), %xmm0
    movsd   %xmm0, L_PLUSA+8(%rbp)
    movsd   L_PLUSB+16(%rbp), %xmm0
    movsd   %xmm0, L_PLUSA+16(%rbp)
    movsd   L_PLUSB+24(%rbp), %xmm0
    movsd   %xmm0, L_PLUSA+24(%rbp)
    movsd   L_PLUSB+32(%rbp), %xmm0
    movsd   %xmm0, L_PLUSA+32(%rbp)
    movsd   L_PLUSB+40(%rbp), %xmm0
    movsd   %xmm0, L_PLUSA+40(%rbp)
    movsd   L_PLUSB+48(%rbp), %xmm0
    movsd   %xmm0, L_PLUSA+48(%rbp)
    .endm

/* ---------------- code ---------------- */
    .text
    .globl  spark_faceflux
    .type   spark_faceflux,@function
spark_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $808, %rsp

    movq    %rdi, L_NN(%rbp)
    movq    %rsi, L_QBASE(%rbp)
    movq    %rdx, L_SHOCKP(%rbp)
    movq    %rcx, L_HYB(%rbp)
    movq    %rdi, %r14                  /* n */
    movq    %r8, %r15                   /* flux pointer */

    movsd   %xmm0, L_TINY(%rbp)
    movsd   %xmm1, L_SMALLD(%rbp)
    movsd   %xmm2, L_SMALLP(%rbp)
    movsd   %xmm3, L_CVISC(%rbp)

    /* exact runtime-folded constants */
    movsd   .LC_085(%rip), %xmm4
    subsd   .LC_075(%rip), %xmm4
    movsd   %xmm4, L_DEN(%rbp)
    movsd   .LC_13(%rip), %xmm4
    divsd   .LC_12(%rip), %xmm4
    movsd   %xmm4, K13_12(%rbp)
    movsd   .LC_one(%rip), %xmm4
    divsd   .LC_three(%rip), %xmm4
    movsd   %xmm4, K1_3(%rbp)
    movsd   .LC_7(%rip), %xmm4
    divsd   .LC_6(%rip), %xmm4
    movsd   %xmm4, K7_6(%rbp)
    movsd   .LC_11(%rip), %xmm4
    divsd   .LC_6(%rip), %xmm4
    movsd   %xmm4, K11_6(%rbp)
    movsd   .LC_one(%rip), %xmm4
    divsd   .LC_6(%rip), %xmm4
    movsd   %xmm4, K1_6(%rbp)
    movsd   .LC_5(%rip), %xmm4
    divsd   .LC_6(%rip), %xmm4
    movsd   %xmm4, K5_6(%rbp)

    /* ---- reconstruct cell -1 (gives q+ for face 0) ---- */
    leaq    168(%rsi), %r13             /* &q[7*(-1+4)] */
    call    .Lflat
    call    .Lrecon
    CPPLUS

    addq    $56, %r13                   /* cell 0 */
    xorq    %rbx, %rbx                  /* face index f = 0 */

/* ======================= face loop ======================= */
.Lloop:
    call    .Lflat
    call    .Lrecon

    /* ---- clamp density and pressure of both face states ---- */
    movsd   L_SMALLD(%rbp), %xmm0
    maxsd   L_PLUSA+0(%rbp), %xmm0
    movsd   %xmm0, L_PLUSA+0(%rbp)
    movsd   L_SMALLD(%rbp), %xmm0
    maxsd   L_MINUSB+0(%rbp), %xmm0
    movsd   %xmm0, L_MINUSB+0(%rbp)
    movsd   L_SMALLP(%rbp), %xmm0
    maxsd   L_PLUSA+32(%rbp), %xmm0
    movsd   %xmm0, L_PLUSA+32(%rbp)
    movsd   L_SMALLP(%rbp), %xmm0
    maxsd   L_MINUSB+32(%rbp), %xmm0
    movsd   %xmm0, L_MINUSB+32(%rbp)

    /* ---- degenerate state test ---- */
    movsd   L_TINY(%rbp), %xmm0
    comisd  L_PLUSA+0(%rbp), %xmm0
    ja      .Lzeroflux
    movsd   L_TINY(%rbp), %xmm0
    comisd  L_PLUSA+32(%rbp), %xmm0
    ja      .Lzeroflux
    movsd   L_TINY(%rbp), %xmm0
    comisd  L_MINUSB+0(%rbp), %xmm0
    ja      .Lzeroflux
    movsd   L_TINY(%rbp), %xmm0
    comisd  L_MINUSB+32(%rbp), %xmm0
    ja      .Lzeroflux

    /* ---- sound speeds and signal speeds ---- */
    movsd   L_PLUSA+40(%rbp), %xmm0
    mulsd   L_PLUSA+32(%rbp), %xmm0
    divsd   L_PLUSA+0(%rbp), %xmm0
    sqrtsd  %xmm0, %xmm0                /* cL */
    movsd   L_MINUSB+40(%rbp), %xmm1
    mulsd   L_MINUSB+32(%rbp), %xmm1
    divsd   L_MINUSB+0(%rbp), %xmm1
    sqrtsd  %xmm1, %xmm1                /* cR */

    movsd   L_PLUSA+8(%rbp), %xmm2
    subsd   %xmm0, %xmm2
    movsd   L_MINUSB+8(%rbp), %xmm3
    subsd   %xmm1, %xmm3
    minsd   %xmm3, %xmm2
    movsd   %xmm2, L_SL(%rbp)
    movsd   L_PLUSA+8(%rbp), %xmm2
    addsd   %xmm0, %xmm2
    movsd   L_MINUSB+8(%rbp), %xmm3
    addsd   %xmm1, %xmm3
    maxsd   %xmm3, %xmm2
    movsd   %xmm2, L_SR(%rbp)

    STATE   L_PLUSA, L_UL, L_FL, L_T5, L_T7
    STATE   L_MINUSB, L_UR, L_FR, L_T6, L_T8

    /* ---- hybrid HLL on shocks ? ---- */
    movq    L_HYB(%rbp), %rax
    testq   %rax, %rax
    je      .Lhllc
    movq    L_SHOCKP(%rbp), %rax
    movq    (%rax,%rbx,8), %rcx
    orq     8(%rax,%rbx,8), %rcx
    jne     .Lhll

/* ---------------- HLLC ---------------- */
.Lhllc:
    xorpd   %xmm1, %xmm1
    movsd   L_SL(%rbp), %xmm0
    comisd  %xmm1, %xmm0
    jae     .Lres_FL                    /* SL >= 0 */

    /* NL, NR */
    movsd   L_SL(%rbp), %xmm0
    subsd   L_PLUSA+8(%rbp), %xmm0      /* NL */
    movsd   %xmm0, L_T3(%rbp)
    movsd   L_SR(%rbp), %xmm1
    subsd   L_MINUSB+8(%rbp), %xmm1     /* NR */
    movsd   %xmm1, L_T4(%rbp)
    /* q* */
    movsd   L_T8(%rbp), %xmm2
    mulsd   %xmm1, %xmm2                /* mR*NR */
    movsd   L_T7(%rbp), %xmm3
    mulsd   %xmm0, %xmm3                /* mL*NL */
    subsd   %xmm3, %xmm2
    addsd   L_PLUSA+32(%rbp), %xmm2
    subsd   L_MINUSB+32(%rbp), %xmm2    /* numerator */
    movsd   L_MINUSB+0(%rbp), %xmm4
    mulsd   %xmm1, %xmm4                /* rhoR*NR */
    movsd   L_PLUSA+0(%rbp), %xmm5
    mulsd   %xmm0, %xmm5                /* rhoL*NL */
    subsd   %xmm5, %xmm4
    divsd   %xmm4, %xmm2                /* q* */
    movsd   %xmm2, L_QS(%rbp)
    /* p* */
    movsd   %xmm2, %xmm6
    subsd   L_PLUSA+8(%rbp), %xmm6
    mulsd   %xmm5, %xmm6
    addsd   L_PLUSA+32(%rbp), %xmm6
    movsd   %xmm6, L_PS(%rbp)

    xorpd   %xmm7, %xmm7
    comisd  %xmm7, %xmm2
    jae     .Lstar_L                    /* q* >= 0 */
    movsd   L_SR(%rbp), %xmm0
    comisd  %xmm7, %xmm0
    jae     .Lstar_R                    /* SR >= 0 */
    jmp     .Lres_FR

.Lstar_L:
    movsd   L_SL(%rbp), %xmm7
    subsd   L_QS(%rbp), %xmm7           /* DL */
    movsd   L_PLUSA+0(%rbp), %xmm0
    mulsd   L_T3(%rbp), %xmm0
    divsd   %xmm7, %xmm0                /* t = rhoL*NL/DL */
    movsd   %xmm0, L_USL+0(%rbp)
    movsd   %xmm0, %xmm1
    mulsd   L_QS(%rbp), %xmm1
    movsd   %xmm1, L_USL+8(%rbp)
    movsd   %xmm0, %xmm1
    mulsd   L_PLUSA+16(%rbp), %xmm1
    movsd   %xmm1, L_USL+16(%rbp)
    movsd   %xmm0, %xmm1
    mulsd   L_PLUSA+24(%rbp), %xmm1
    movsd   %xmm1, L_USL+24(%rbp)
    movsd   L_T5(%rbp), %xmm1           /* EL */
    mulsd   L_T3(%rbp), %xmm1
    movsd   L_PS(%rbp), %xmm2
    mulsd   L_QS(%rbp), %xmm2
    addsd   %xmm2, %xmm1
    movsd   L_PLUSA+32(%rbp), %xmm2
    mulsd   L_PLUSA+8(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    divsd   %xmm7, %xmm1
    movsd   %xmm1, L_USL+32(%rbp)
    movsd   L_SL(%rbp), %xmm7
    COMB5   L_FL, L_USL, L_UL
    jmp     .Lvisc

.Lstar_R:
    movsd   L_SR(%rbp), %xmm7
    subsd   L_QS(%rbp), %xmm7           /* DR */
    movsd   L_MINUSB+0(%rbp), %xmm0
    mulsd   L_T4(%rbp), %xmm0
    divsd   %xmm7, %xmm0                /* t = rhoR*NR/DR */
    movsd   %xmm0, L_USR+0(%rbp)
    movsd   %xmm0, %xmm1
    mulsd   L_QS(%rbp), %xmm1
    movsd   %xmm1, L_USR+8(%rbp)
    movsd   %xmm0, %xmm1
    mulsd   L_MINUSB+16(%rbp), %xmm1
    movsd   %xmm1, L_USR+16(%rbp)
    movsd   %xmm0, %xmm1
    mulsd   L_MINUSB+24(%rbp), %xmm1
    movsd   %xmm1, L_USR+24(%rbp)
    movsd   L_T6(%rbp), %xmm1           /* ER */
    mulsd   L_T4(%rbp), %xmm1
    movsd   L_PS(%rbp), %xmm2
    mulsd   L_QS(%rbp), %xmm2
    addsd   %xmm2, %xmm1
    movsd   L_MINUSB+32(%rbp), %xmm2
    mulsd   L_MINUSB+8(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    divsd   %xmm7, %xmm1
    movsd   %xmm1, L_USR+32(%rbp)
    movsd   L_SR(%rbp), %xmm7
    COMB5   L_FR, L_USR, L_UR
    jmp     .Lvisc

/* ---------------- HLL (hybrid on shocks) ---------------- */
.Lhll:
    xorpd   %xmm1, %xmm1
    movsd   L_SL(%rbp), %xmm0
    comisd  %xmm1, %xmm0
    ja      .Lres_FL                    /* SL > 0 */
    movsd   L_SR(%rbp), %xmm0
    comisd  %xmm1, %xmm0
    jb      .Lres_FR                    /* SR < 0 */
    movsd   L_SR(%rbp), %xmm8
    movsd   L_SL(%rbp), %xmm9
    movsd   %xmm8, %xmm10
    mulsd   %xmm9, %xmm10               /* SR*SL */
    movsd   %xmm8, %xmm11
    subsd   %xmm9, %xmm11               /* SR-SL */
    .irp k,0,8,16,24,32
    movsd   L_FL+\k(%rbp), %xmm0
    mulsd   %xmm8, %xmm0
    movsd   L_FR+\k(%rbp), %xmm1
    mulsd   %xmm9, %xmm1
    subsd   %xmm1, %xmm0
    movsd   L_UR+\k(%rbp), %xmm2
    subsd   L_UL+\k(%rbp), %xmm2
    mulsd   %xmm10, %xmm2
    addsd   %xmm2, %xmm0
    divsd   %xmm11, %xmm0
    movsd   %xmm0, L_RES+\k(%rbp)
    .endr
    jmp     .Lvisc

.Lres_FL:
    CP5     L_FL
    jmp     .Lvisc

.Lres_FR:
    CP5     L_FR
    jmp     .Lvisc

.Lzeroflux:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, L_RES+0(%rbp)
    movsd   %xmm0, L_RES+8(%rbp)
    movsd   %xmm0, L_RES+16(%rbp)
    movsd   %xmm0, L_RES+24(%rbp)
    movsd   %xmm0, L_RES+32(%rbp)

/* ---------------- artificial viscosity + store ---------------- */
.Lvisc:
    movsd   -48(%r13), %xmm0            /* uA */
    subsd   8(%r13), %xmm0              /* uA - uB */
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    mulsd   L_CVISC(%rbp), %xmm0        /* nu */
    movsd   %xmm0, L_T0(%rbp)

    /* E^v of cell A */
    movsd   -48(%r13), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   -40(%r13), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   -32(%r13), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    mulsd   -56(%r13), %xmm1
    mulsd   .LC_half(%rip), %xmm1
    addsd   -8(%r13), %xmm1
    movsd   %xmm1, L_T1(%rbp)
    /* E^v of cell B */
    movsd   8(%r13), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   16(%r13), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   24(%r13), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    mulsd   (%r13), %xmm1
    mulsd   .LC_half(%rip), %xmm1
    addsd   48(%r13), %xmm1
    movsd   %xmm1, L_T2(%rbp)

    movsd   L_T0(%rbp), %xmm7           /* nu */
    /* mass */
    movsd   -56(%r13), %xmm0
    subsd   (%r13), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   L_RES+0(%rbp), %xmm0
    movsd   %xmm0, 0(%r15)
    /* x-momentum */
    movsd   -56(%r13), %xmm0
    mulsd   -48(%r13), %xmm0
    movsd   (%r13), %xmm1
    mulsd   8(%r13), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   %xmm7, %xmm0
    addsd   L_RES+8(%rbp), %xmm0
    movsd   %xmm0, 8(%r15)
    /* y-momentum */
    movsd   -56(%r13), %xmm0
    mulsd   -40(%r13), %xmm0
    movsd   (%r13), %xmm1
    mulsd   16(%r13), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   %xmm7, %xmm0
    addsd   L_RES+16(%rbp), %xmm0
    movsd   %xmm0, 16(%r15)
    /* z-momentum */
    movsd   -56(%r13), %xmm0
    mulsd   -32(%r13), %xmm0
    movsd   (%r13), %xmm1
    mulsd   24(%r13), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   %xmm7, %xmm0
    addsd   L_RES+24(%rbp), %xmm0
    movsd   %xmm0, 24(%r15)
    /* energy */
    movsd   L_T1(%rbp), %xmm0
    subsd   L_T2(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   L_RES+32(%rbp), %xmm0
    movsd   %xmm0, 32(%r15)

    CPPLUS
    addq    $56, %r13
    addq    $40, %r15
    addq    $1, %rbx
    cmpq    %r14, %rbx
    jle     .Lloop

    addq    $808, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/* ================= internal helpers ================= */

/* .Lflat : f_C -> L_FC , cell base in %r13 */
.Lflat:
    leaq    -56(%r13), %rdi
    call    .Lftilde
    movsd   %xmm0, L_T0(%rbp)
    movq    %r13, %rdi
    call    .Lftilde
    movsd   %xmm0, L_T1(%rbp)
    leaq    56(%r13), %rdi
    call    .Lftilde
    movsd   L_T0(%rbp), %xmm1
    minsd   L_T1(%rbp), %xmm1
    minsd   %xmm0, %xmm1
    movsd   %xmm1, L_FC(%rbp)
    ret

/* .Lftilde : %rdi -> cell j base ; result in %xmm0 */
.Lftilde:
    movsd   88(%rdi), %xmm0             /* p_{j+1} */
    subsd   -24(%rdi), %xmm0            /* - p_{j-1} */
    andpd   .LC_abs(%rip), %xmm0        /* dp */
    movsd   144(%rdi), %xmm1            /* p_{j+2} */
    subsd   -80(%rdi), %xmm1            /* - p_{j-2} */
    andpd   .LC_abs(%rip), %xmm1
    maxsd   .LC_eta(%rip), %xmm1
    movsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2                /* b */
    movsd   40(%rdi), %xmm3             /* gamma */
    mulsd   32(%rdi), %xmm3             /* * p */
    divsd   %xmm3, %xmm0                /* Z */
    movsd   .LC_085(%rip), %xmm4
    subsd   %xmm2, %xmm4
    divsd   L_DEN(%rbp), %xmm4
    minsd   .LC_one(%rip), %xmm4
    maxsd   .LC_zero(%rip), %xmm4       /* a */
    movsd   64(%rdi), %xmm5             /* u_{j+1} */
    comisd  -48(%rdi), %xmm5            /* vs u_{j-1} */
    jb      .Lft_c
    movsd   .LC_one(%rip), %xmm0
    ret
.Lft_c:
    movsd   .LC_075(%rip), %xmm6
    subsd   %xmm0, %xmm6
    divsd   .LC_half(%rip), %xmm6
    minsd   .LC_one(%rip), %xmm6
    maxsd   %xmm4, %xmm6
    movapd  %xmm6, %xmm0
    ret

/* .Lrecon : reconstruct all 7 variables of cell at %r13
             -> L_PLUSB (q+) and L_MINUSB (q-) ; needs L_FC */
.Lrecon:
    movq    %r13, %r11
    xorq    %r10, %r10
.Lrecon_lp:
    leaq    (%r11,%r10,8), %rsi
    call    .Lweno
    leaq    L_PLUSB(%rbp), %rcx
    movsd   %xmm0, (%rcx,%r10,8)
    leaq    L_MINUSB(%rbp), %rcx
    movsd   %xmm1, (%rcx,%r10,8)
    addq    $1, %r10
    cmpq    $7, %r10
    jne     .Lrecon_lp
    ret

/* .Lweno : %rsi -> q_0 of one variable (stride 56 bytes per cell)
            out: %xmm0 = q+ , %xmm1 = q-   ; needs L_FC */
.Lweno:
    movsd   -112(%rsi), %xmm0           /* a = q_{-2} */
    movsd   -56(%rsi), %xmm1            /* b = q_{-1} */
    movsd   (%rsi), %xmm2               /* c = q_0 */
    movsd   56(%rsi), %xmm3             /* d = q_{+1} */
    movsd   112(%rsi), %xmm4            /* e = q_{+2} */

    /* beta1 */
    movsd   %xmm1, %xmm5
    addsd   %xmm5, %xmm5
    movsd   %xmm0, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm2, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   K13_12(%rbp), %xmm6
    movsd   %xmm1, %xmm7
    mulsd   .LC_four(%rip), %xmm7
    movsd   %xmm0, %xmm8
    subsd   %xmm7, %xmm8
    movsd   %xmm2, %xmm9
    mulsd   .LC_three(%rip), %xmm9
    addsd   %xmm9, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   .LC_quarter(%rip), %xmm8
    addsd   %xmm8, %xmm6
    movsd   %xmm6, L_W0(%rbp)
    /* beta2 */
    movsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm5
    movsd   %xmm1, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   K13_12(%rbp), %xmm6
    movsd   %xmm1, %xmm7
    subsd   %xmm3, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   .LC_quarter(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, L_W1(%rbp)
    /* beta3 */
    movsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm5
    movsd   %xmm2, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm4, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   K13_12(%rbp), %xmm6
    movsd   %xmm2, %xmm7
    mulsd   .LC_three(%rip), %xmm7
    movsd   %xmm3, %xmm8
    mulsd   .LC_four(%rip), %xmm8
    subsd   %xmm8, %xmm7
    addsd   %xmm4, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   .LC_quarter(%rip), %xmm7
    addsd   %xmm7, %xmm6                /* beta3 in xmm6 */
    movsd   %xmm6, L_W2(%rbp)

    /* tau5 */
    movsd   L_W0(%rbp), %xmm7
    subsd   %xmm6, %xmm7
    andpd   .LC_abs(%rip), %xmm7
    /* s_k = 1 + tau5/(beta_k + 1e-36) */
    movsd   L_W0(%rbp), %xmm8
    addsd   .LC_eps36(%rip), %xmm8
    movsd   %xmm7, %xmm9
    divsd   %xmm8, %xmm9
    addsd   .LC_one(%rip), %xmm9        /* s1 */
    movsd   L_W1(%rbp), %xmm8
    addsd   .LC_eps36(%rip), %xmm8
    movsd   %xmm7, %xmm10
    divsd   %xmm8, %xmm10
    addsd   .LC_one(%rip), %xmm10       /* s2 */
    movsd   %xmm6, %xmm8
    addsd   .LC_eps36(%rip), %xmm8
    divsd   %xmm8, %xmm7
    addsd   .LC_one(%rip), %xmm7        /* s3 */

    mulsd   .LC_g06(%rip), %xmm10       /* alpha_2 (both) */
    movsd   %xmm9, %xmm11
    mulsd   .LC_g01(%rip), %xmm11       /* alpha+_1 */
    movsd   %xmm7, %xmm12
    mulsd   .LC_g03(%rip), %xmm12       /* alpha+_3 */
    mulsd   .LC_g03(%rip), %xmm9        /* alpha-_1 */
    mulsd   .LC_g01(%rip), %xmm7        /* alpha-_3 */

    movsd   %xmm11, %xmm13
    addsd   %xmm10, %xmm13
    addsd   %xmm12, %xmm13              /* sum+ */
    movsd   %xmm9, %xmm14
    addsd   %xmm10, %xmm14
    addsd   %xmm7, %xmm14               /* sum- */

    divsd   %xmm13, %xmm11              /* w+_1 */
    movsd   %xmm10, %xmm15
    divsd   %xmm13, %xmm15              /* w+_2 */
    divsd   %xmm13, %xmm12              /* w+_3 */
    divsd   %xmm14, %xmm9               /* w-_1 */
    divsd   %xmm14, %xmm10              /* w-_2 */
    divsd   %xmm14, %xmm7               /* w-_3 */

    /* plus-side polynomials */
    movsd   %xmm0, %xmm5
    mulsd   K1_3(%rbp), %xmm5
    movsd   %xmm1, %xmm6
    mulsd   K7_6(%rbp), %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm2, %xmm6
    mulsd   K11_6(%rbp), %xmm6
    addsd   %xmm6, %xmm5                /* P1 */
    mulsd   %xmm11, %xmm5
    movsd   %xmm1, %xmm6
    mulsd   K1_6(%rbp), %xmm6
    movsd   %xmm2, %xmm8
    mulsd   K5_6(%rbp), %xmm8
    subsd   %xmm6, %xmm8
    movsd   %xmm3, %xmm6
    mulsd   K1_3(%rbp), %xmm6
    addsd   %xmm6, %xmm8                /* P2 */
    mulsd   %xmm15, %xmm8
    addsd   %xmm8, %xmm5
    movsd   %xmm2, %xmm6
    mulsd   K1_3(%rbp), %xmm6
    movsd   %xmm3, %xmm8
    mulsd   K5_6(%rbp), %xmm8
    addsd   %xmm8, %xmm6
    movsd   %xmm4, %xmm8
    mulsd   K1_6(%rbp), %xmm8
    subsd   %xmm8, %xmm6                /* P3 */
    mulsd   %xmm12, %xmm6
    addsd   %xmm6, %xmm5                /* sum w+_k P_k */

    /* minus-side polynomials */
    movsd   %xmm0, %xmm6
    mulsd   K1_6(%rbp), %xmm6
    movsd   %xmm1, %xmm8
    mulsd   K5_6(%rbp), %xmm8
    subsd   %xmm6, %xmm8
    movsd   %xmm2, %xmm6
    mulsd   K1_3(%rbp), %xmm6
    addsd   %xmm6, %xmm8                /* M1 */
    mulsd   %xmm9, %xmm8
    movsd   %xmm8, %xmm13
    movsd   %xmm1, %xmm6
    mulsd   K1_3(%rbp), %xmm6
    movsd   %xmm2, %xmm8
    mulsd   K5_6(%rbp), %xmm8
    addsd   %xmm8, %xmm6
    movsd   %xmm3, %xmm8
    mulsd   K1_6(%rbp), %xmm8
    subsd   %xmm8, %xmm6                /* M2 */
    mulsd   %xmm10, %xmm6
    addsd   %xmm6, %xmm13
    movsd   %xmm2, %xmm6
    mulsd   K11_6(%rbp), %xmm6
    movsd   %xmm3, %xmm8
    mulsd   K7_6(%rbp), %xmm8
    subsd   %xmm8, %xmm6
    movsd   %xmm4, %xmm8
    mulsd   K1_3(%rbp), %xmm8
    addsd   %xmm8, %xmm6                /* M3 */
    mulsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm13               /* sum w-_k M_k */

    /* flattening blend */
    movsd   L_FC(%rbp), %xmm14
    mulsd   %xmm14, %xmm5
    mulsd   %xmm14, %xmm13
    movsd   .LC_one(%rip), %xmm6
    subsd   %xmm14, %xmm6
    movsd   %xmm2, %xmm8
    mulsd   %xmm6, %xmm8
    addsd   %xmm8, %xmm5                /* q+ */
    addsd   %xmm8, %xmm13               /* q- */

    /* monotonicity safeguard */
    movsd   %xmm5, %xmm6
    subsd   %xmm2, %xmm6
    movsd   %xmm2, %xmm8
    subsd   %xmm13, %xmm8
    mulsd   %xmm8, %xmm6
    xorpd   %xmm9, %xmm9
    comisd  %xmm9, %xmm6
    ja      .Lweno_ok
    movapd  %xmm2, %xmm5
    movapd  %xmm2, %xmm13
.Lweno_ok:
    movapd  %xmm5, %xmm0
    movapd  %xmm13, %xmm1
    ret

    .size   spark_faceflux, .-spark_faceflux

/* ================= constants ================= */
    .section .rodata
    .align 8
.LC_one:        .double 1.0
.LC_three:      .double 3.0
.LC_four:       .double 4.0
.LC_five:       .double 5.0
.LC_quarter:    .double 0.25
.LC_half:       .double 0.5
.LC_zero:       .double 0.0
.LC_13:         .double 13.0
.LC_12:         .double 12.0
.LC_11:         .double 11.0
.LC_7:          .double 7.0
.LC_6:          .double 6.0
.LC_5:          .double 5.0
.LC_085:        .double 0.85
.LC_075:        .double 0.75
.LC_eps36:      .double 1e-36
.LC_eta:        .double 1e-99
.LC_g01:        .double 0.1
.LC_g06:        .double 0.6
.LC_g03:        .double 0.3
    .align 16
.LC_abs:        .quad 0x7fffffffffffffff
                .quad 0x7fffffffffffffff
