/* spark_riemann -- HLLC Riemann solver with an HLLE switch (x86-64, SysV ABI)
 *
 * Local stack map (offsets from rsp), all 8 bytes each:
 *    0 rho_L     8 u_L    16 v_L    24 w_L    32 p_L   40 gam_L  48 eps_L
 *   56 rho_R    64 u_R    72 v_R    80 w_R    88 p_R   96 gam_R 104 eps_R
 *  112 S_L     120 S_R   128 A     136 B     144 q*   152 p*
 *  160 U_L[0..4]  (160 168 176 184 192)
 *  200 U_R[0..4]  (200 208 216 224 232)
 *  240 F_L[0..4]  (240 248 256 264 272)
 *  280 F_R[0..4]  (280 288 296 304 312)
 *  320 tiny  328 c_L  336 c_R
 *  344 Ustar[0..4] (344 352 360 368 376)
 */

    .text
    .globl  spark_riemann
    .type   spark_riemann, @function

spark_riemann:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $384, %rsp

    movsd   %xmm0, 320(%rsp)            /* tiny */

    xorl    %r11d, %r11d
    testq   %r8, %r8
    setne   %r11b                       /* r11d = (hybrid != 0) */

    leaq    1(%rdi), %rbx               /* rbx = number of faces = n+1 */
    movq    %rdx, %r12                  /* r12 = &qp[0]   : L of face 0 */
    leaq    56(%rsi), %r13              /* r13 = &qm[7]   : R of face 0 */
    movq    %rcx, %r14                  /* r14 = &shock[0]: shock of cell f-1 */
    movq    %r9,  %r15                  /* r15 = &flux[0] */

/* ------------------------------------------------------------------ */
.Lface:
    /* ---- load left state L = qp of cell f-1 ---- */
    movupd  (%r12), %xmm0
    movupd  %xmm0, (%rsp)
    movupd  16(%r12), %xmm0
    movupd  %xmm0, 16(%rsp)
    movupd  32(%r12), %xmm0
    movupd  %xmm0, 32(%rsp)
    movsd   48(%r12), %xmm0
    movsd   %xmm0, 48(%rsp)

    /* ---- load right state R = qm of cell f ---- */
    movupd  (%r13), %xmm0
    movupd  %xmm0, 56(%rsp)
    movupd  16(%r13), %xmm0
    movupd  %xmm0, 72(%rsp)
    movupd  32(%r13), %xmm0
    movupd  %xmm0, 88(%rsp)
    movsd   48(%r13), %xmm0
    movsd   %xmm0, 104(%rsp)

    /* ---- 0 < rho < tiny or 0 < p < tiny  ==>  zero flux ---- */
    movsd   320(%rsp), %xmm4            /* tiny */
    pxor    %xmm15, %xmm15              /* 0.0 */

    movsd   (%rsp), %xmm0               /* rho_L */
    ucomisd %xmm15, %xmm0
    jbe     .Lchk_pL
    ucomisd %xmm4, %xmm0
    jb      .Lzero
.Lchk_pL:
    movsd   32(%rsp), %xmm0             /* p_L */
    ucomisd %xmm15, %xmm0
    jbe     .Lchk_rhoR
    ucomisd %xmm4, %xmm0
    jb      .Lzero
.Lchk_rhoR:
    movsd   56(%rsp), %xmm0             /* rho_R */
    ucomisd %xmm15, %xmm0
    jbe     .Lchk_pR
    ucomisd %xmm4, %xmm0
    jb      .Lzero
.Lchk_pR:
    movsd   88(%rsp), %xmm0             /* p_R */
    ucomisd %xmm15, %xmm0
    jbe     .Lspeeds
    ucomisd %xmm4, %xmm0
    jb      .Lzero

/* ---- sound speeds and wave speeds ---- */
.Lspeeds:
    movsd   40(%rsp), %xmm0             /* gamma_L */
    mulsd   32(%rsp), %xmm0             /* gamma_L*p_L */
    divsd   (%rsp), %xmm0               /* a_L^2 */
    sqrtsd  %xmm0, %xmm0                /* c_L */
    movsd   %xmm0, 328(%rsp)

    movsd   96(%rsp), %xmm0             /* gamma_R */
    mulsd   88(%rsp), %xmm0
    divsd   56(%rsp), %xmm0             /* a_R^2 */
    sqrtsd  %xmm0, %xmm0                /* c_R */
    movsd   %xmm0, 336(%rsp)

    /* S_L = min(u_L-c_L, u_R-c_R) */
    movsd   8(%rsp), %xmm0
    subsd   328(%rsp), %xmm0
    movsd   64(%rsp), %xmm1
    subsd   336(%rsp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, 112(%rsp)

    /* S_R = max(u_L+c_L, u_R+c_R) */
    movsd   8(%rsp), %xmm0
    addsd   328(%rsp), %xmm0
    movsd   64(%rsp), %xmm1
    addsd   336(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 120(%rsp)

/* ---- conservative state and flux of the left state ---- */
    movsd   8(%rsp), %xmm0
    mulsd   %xmm0, %xmm0                /* u_L^2 */
    movsd   16(%rsp), %xmm1
    mulsd   %xmm1, %xmm1                /* v_L^2 */
    addsd   %xmm1, %xmm0
    movsd   24(%rsp), %xmm1
    mulsd   %xmm1, %xmm1                /* w_L^2 */
    addsd   %xmm1, %xmm0                /* |u_L|^2 */
    movsd   (%rsp), %xmm2               /* rho_L */
    mulsd   %xmm2, %xmm0
    mulsd   .LC_half(%rip), %xmm0
    addsd   48(%rsp), %xmm0             /* E_L */
    movsd   %xmm0, 192(%rsp)            /* U_L[4] */

    movsd   8(%rsp), %xmm1
    mulsd   %xmm2, %xmm1                /* rho_L*u_L */
    movsd   %xmm2, 160(%rsp)            /* U_L[0] */
    movsd   %xmm1, 168(%rsp)            /* U_L[1] */
    movsd   %xmm1, 240(%rsp)            /* F_L[0] */

    movsd   16(%rsp), %xmm3
    mulsd   %xmm2, %xmm3
    movsd   %xmm3, 176(%rsp)            /* U_L[2] */

    movsd   24(%rsp), %xmm3
    mulsd   %xmm2, %xmm3
    movsd   %xmm3, 184(%rsp)            /* U_L[3] */

    movsd   8(%rsp), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   32(%rsp), %xmm3
    movsd   %xmm3, 248(%rsp)            /* F_L[1] */

    movsd   16(%rsp), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, 256(%rsp)            /* F_L[2] */

    movsd   24(%rsp), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, 264(%rsp)            /* F_L[3] */

    movsd   32(%rsp), %xmm3
    addsd   %xmm0, %xmm3                /* E_L + p_L */
    mulsd   8(%rsp), %xmm3
    movsd   %xmm3, 272(%rsp)            /* F_L[4] */

/* ---- conservative state and flux of the right state ---- */
    movsd   64(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   72(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   80(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0                /* |u_R|^2 */
    movsd   56(%rsp), %xmm2             /* rho_R */
    mulsd   %xmm2, %xmm0
    mulsd   .LC_half(%rip), %xmm0
    addsd   104(%rsp), %xmm0            /* E_R */
    movsd   %xmm0, 232(%rsp)            /* U_R[4] */

    movsd   64(%rsp), %xmm1
    mulsd   %xmm2, %xmm1                /* rho_R*u_R */
    movsd   %xmm2, 200(%rsp)            /* U_R[0] */
    movsd   %xmm1, 208(%rsp)            /* U_R[1] */
    movsd   %xmm1, 280(%rsp)            /* F_R[0] */

    movsd   72(%rsp), %xmm3
    mulsd   %xmm2, %xmm3
    movsd   %xmm3, 216(%rsp)            /* U_R[2] */

    movsd   80(%rsp), %xmm3
    mulsd   %xmm2, %xmm3
    movsd   %xmm3, 224(%rsp)            /* U_R[3] */

    movsd   64(%rsp), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   88(%rsp), %xmm3
    movsd   %xmm3, 288(%rsp)            /* F_R[1] */

    movsd   72(%rsp), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, 296(%rsp)            /* F_R[2] */

    movsd   80(%rsp), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, 304(%rsp)            /* F_R[3] */

    movsd   88(%rsp), %xmm3
    addsd   %xmm0, %xmm3                /* E_R + p_R */
    mulsd   64(%rsp), %xmm3
    movsd   %xmm3, 312(%rsp)            /* F_R[4] */

/* ---- which solver to use? ---- */
    testl   %r11d, %r11d
    je      .Lhllc
    movq    (%r14), %rax                /* shock of cell f-1 */
    orq     8(%r14), %rax               /* shock of cell f   */
    jne     .Lhlle

/* ================================================================== */
/* ---------------------------- HLLC -------------------------------- */
/* ================================================================== */
.Lhllc:
    pxor    %xmm15, %xmm15
    movsd   112(%rsp), %xmm0            /* S_L */
    ucomisd %xmm15, %xmm0
    jae     .Lflux_eq_FL                /* S_L >= 0  ->  F_L */

    /* A = rho_R*(S_R-u_R), B = rho_L*(S_L-u_L) */
    movsd   120(%rsp), %xmm0            /* S_R */
    subsd   64(%rsp), %xmm0             /* S_R-u_R */
    movsd   56(%rsp), %xmm1             /* rho_R */
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 128(%rsp)            /* A */

    movsd   112(%rsp), %xmm2            /* S_L */
    subsd   8(%rsp), %xmm2              /* S_L-u_L = N_L */
    movsd   (%rsp), %xmm3               /* rho_L */
    mulsd   %xmm2, %xmm3
    movsd   %xmm3, 136(%rsp)            /* B */

    /* q* = (rho_R u_R (S_R-u_R) - rho_L u_L (S_L-u_L) + p_L - p_R) / (A-B) */
    movsd   56(%rsp), %xmm4
    mulsd   64(%rsp), %xmm4             /* rho_R*u_R */
    mulsd   %xmm0, %xmm4                /* rho_R u_R (S_R-u_R) */
    movsd   (%rsp), %xmm5
    mulsd   8(%rsp), %xmm5              /* rho_L*u_L */
    mulsd   %xmm2, %xmm5                /* rho_L u_L (S_L-u_L) */
    subsd   %xmm5, %xmm4
    addsd   32(%rsp), %xmm4             /* + p_L */
    subsd   88(%rsp), %xmm4             /* - p_R */

    movsd   128(%rsp), %xmm5            /* A */
    subsd   136(%rsp), %xmm5            /* A - B */
    divsd   %xmm5, %xmm4                /* q* */
    movsd   %xmm4, 144(%rsp)

    /* p* = rho_L*N_L*(q*-u_L) + p_L = B*(q*-u_L) + p_L */
    movsd   %xmm4, %xmm5
    subsd   8(%rsp), %xmm5              /* q* - u_L */
    mulsd   136(%rsp), %xmm5            /* B*(q*-u_L) */
    addsd   32(%rsp), %xmm5
    movsd   %xmm5, 152(%rsp)            /* p* */

    pxor    %xmm15, %xmm15
    ucomisd %xmm15, %xmm4               /* q* ? 0 */
    jb      .Lhllc_Rbranch              /* q* < 0 */

    /* ---- S_L < 0, q* >= 0 :  F = F_L + S_L (U*_L - U_L) ---- */
    movsd   112(%rsp), %xmm0            /* S_L */
    subsd   8(%rsp), %xmm0              /* N_L */
    movsd   112(%rsp), %xmm1            /* S_L */
    subsd   144(%rsp), %xmm1            /* D_L = S_L - q* */
    movsd   136(%rsp), %xmm2            /* B */
    divsd   %xmm1, %xmm2                /* k_L = rho_L*N_L/D_L */
    movsd   %xmm2, 344(%rsp)            /* Ustar[0] */

    movsd   144(%rsp), %xmm3            /* q* */
    mulsd   %xmm2, %xmm3
    movsd   %xmm3, 352(%rsp)            /* Ustar[1] */

    movsd   16(%rsp), %xmm3             /* v_L */
    mulsd   %xmm2, %xmm3
    movsd   %xmm3, 360(%rsp)            /* Ustar[2] */

    movsd   24(%rsp), %xmm3             /* w_L */
    mulsd   %xmm2, %xmm3
    movsd   %xmm3, 368(%rsp)            /* Ustar[3] */

    movsd   192(%rsp), %xmm3            /* E_L */
    mulsd   %xmm0, %xmm3                /* E_L*N_L */
    movsd   152(%rsp), %xmm4            /* p* */
    mulsd   144(%rsp), %xmm4            /* p**q* */
    addsd   %xmm4, %xmm3
    movsd   32(%rsp), %xmm4             /* p_L */
    mulsd   8(%rsp), %xmm4              /* p_L*u_L */
    subsd   %xmm4, %xmm3
    divsd   %xmm1, %xmm3
    movsd   %xmm3, 376(%rsp)            /* Ustar[4] */

    movsd   112(%rsp), %xmm8            /* S_L */
    movsd   344(%rsp), %xmm0
    subsd   160(%rsp), %xmm0
    mulsd   %xmm8, %xmm0
    addsd   240(%rsp), %xmm0
    movsd   %xmm0, 0(%r15)
    movsd   352(%rsp), %xmm0
    subsd   168(%rsp), %xmm0
    mulsd   %xmm8, %xmm0
    addsd   248(%rsp), %xmm0
    movsd   %xmm0, 8(%r15)
    movsd   360(%rsp), %xmm0
    subsd   176(%rsp), %xmm0
    mulsd   %xmm8, %xmm0
    addsd   256(%rsp), %xmm0
    movsd   %xmm0, 16(%r15)
    movsd   368(%rsp), %xmm0
    subsd   184(%rsp), %xmm0
    mulsd   %xmm8, %xmm0
    addsd   264(%rsp), %xmm0
    movsd   %xmm0, 24(%r15)
    movsd   376(%rsp), %xmm0
    subsd   192(%rsp), %xmm0
    mulsd   %xmm8, %xmm0
    addsd   272(%rsp), %xmm0
    movsd   %xmm0, 32(%r15)
    jmp     .Lnext

.Lhllc_Rbranch:
    movsd   120(%rsp), %xmm0            /* S_R */
    ucomisd %xmm15, %xmm0              /* S_R ? 0 */
    jae     .LstarR                     /* S_R >= 0 -> use U*_R */
    leaq    280(%rsp), %rsi             /* else flux = F_R */
    jmp     .Lcopy_flux

/* ---- S_L < 0, q* < 0, S_R >= 0 :  F = F_R + S_R (U*_R - U_R) ---- */
.LstarR:
    movsd   120(%rsp), %xmm0            /* S_R */
    subsd   64(%rsp), %xmm0             /* N_R */
    movsd   120(%rsp), %xmm1            /* S_R */
    subsd   144(%rsp), %xmm1            /* D_R = S_R - q* */
    movsd   128(%rsp), %xmm2            /* A */
    divsd   %xmm1, %xmm2                /* k_R = rho_R*N_R/D_R */
    movsd   %xmm2, 344(%rsp)            /* Ustar[0] */

    movsd   144(%rsp), %xmm3            /* q* */
    mulsd   %xmm2, %xmm3
    movsd   %xmm3, 352(%rsp)            /* Ustar[1] */

    movsd   72(%rsp), %xmm3             /* v_R */
    mulsd   %xmm2, %xmm3
    movsd   %xmm3, 360(%rsp)            /* Ustar[2] */

    movsd   80(%rsp), %xmm3             /* w_R */
    mulsd   %xmm2, %xmm3
    movsd   %xmm3, 368(%rsp)            /* Ustar[3] */

    movsd   232(%rsp), %xmm3            /* E_R */
    mulsd   %xmm0, %xmm3                /* E_R*N_R */
    movsd   152(%rsp), %xmm4            /* p* */
    mulsd   144(%rsp), %xmm4            /* p**q* */
    addsd   %xmm4, %xmm3
    movsd   88(%rsp), %xmm4             /* p_R */
    mulsd   64(%rsp), %xmm4             /* p_R*u_R */
    subsd   %xmm4, %xmm3
    divsd   %xmm1, %xmm3
    movsd   %xmm3, 376(%rsp)            /* Ustar[4] */

    movsd   120(%rsp), %xmm8            /* S_R */
    movsd   344(%rsp), %xmm0
    subsd   200(%rsp), %xmm0
    mulsd   %xmm8, %xmm0
    addsd   280(%rsp), %xmm0
    movsd   %xmm0, 0(%r15)
    movsd   352(%rsp), %xmm0
    subsd   208(%rsp), %xmm0
    mulsd   %xmm8, %xmm0
    addsd   288(%rsp), %xmm0
    movsd   %xmm0, 8(%r15)
    movsd   360(%rsp), %xmm0
    subsd   216(%rsp), %xmm0
    mulsd   %xmm8, %xmm0
    addsd   296(%rsp), %xmm0
    movsd   %xmm0, 16(%r15)
    movsd   368(%rsp), %xmm0
    subsd   224(%rsp), %xmm0
    mulsd   %xmm8, %xmm0
    addsd   304(%rsp), %xmm0
    movsd   %xmm0, 24(%r15)
    movsd   376(%rsp), %xmm0
    subsd   232(%rsp), %xmm0
    mulsd   %xmm8, %xmm0
    addsd   312(%rsp), %xmm0
    movsd   %xmm0, 32(%r15)
    jmp     .Lnext

/* ================================================================== */
/* ---------------------------- HLLE -------------------------------- */
/* ================================================================== */
.Lhlle:
    pxor    %xmm15, %xmm15
    movsd   112(%rsp), %xmm7            /* S_L */
    ucomisd %xmm15, %xmm7
    ja      .Lflux_eq_FL                /* S_L > 0 -> F_L */
    movsd   120(%rsp), %xmm6            /* S_R */
    ucomisd %xmm15, %xmm6
    jb      .Lflux_eq_FR                /* S_R < 0 -> F_R */

    movsd   %xmm6, %xmm8
    mulsd   %xmm7, %xmm8                /* S_R*S_L */
    movsd   %xmm6, %xmm9
    subsd   %xmm7, %xmm9                /* S_R-S_L */

    /* component 0 */
    movsd   240(%rsp), %xmm0
    mulsd   %xmm6, %xmm0                /* S_R*F_L[0] */
    movsd   280(%rsp), %xmm1
    mulsd   %xmm7, %xmm1                /* S_L*F_R[0] */
    subsd   %xmm1, %xmm0
    movsd   200(%rsp), %xmm1
    subsd   160(%rsp), %xmm1            /* U_R[0]-U_L[0] */
    mulsd   %xmm8, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm9, %xmm0
    movsd   %xmm0, 0(%r15)
    /* component 1 */
    movsd   248(%rsp), %xmm0
    mulsd   %xmm6, %xmm0
    movsd   288(%rsp), %xmm1
    mulsd   %xmm7, %xmm1
    subsd   %xmm1, %xmm0
    movsd   208(%rsp), %xmm1
    subsd   168(%rsp), %xmm1
    mulsd   %xmm8, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm9, %xmm0
    movsd   %xmm0, 8(%r15)
    /* component 2 */
    movsd   256(%rsp), %xmm0
    mulsd   %xmm6, %xmm0
    movsd   296(%rsp), %xmm1
    mulsd   %xmm7, %xmm1
    subsd   %xmm1, %xmm0
    movsd   216(%rsp), %xmm1
    subsd   176(%rsp), %xmm1
    mulsd   %xmm8, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm9, %xmm0
    movsd   %xmm0, 16(%r15)
    /* component 3 */
    movsd   264(%rsp), %xmm0
    mulsd   %xmm6, %xmm0
    movsd   304(%rsp), %xmm1
    mulsd   %xmm7, %xmm1
    subsd   %xmm1, %xmm0
    movsd   224(%rsp), %xmm1
    subsd   184(%rsp), %xmm1
    mulsd   %xmm8, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm9, %xmm0
    movsd   %xmm0, 24(%r15)
    /* component 4 */
    movsd   272(%rsp), %xmm0
    mulsd   %xmm6, %xmm0
    movsd   312(%rsp), %xmm1
    mulsd   %xmm7, %xmm1
    subsd   %xmm1, %xmm0
    movsd   232(%rsp), %xmm1
    subsd   192(%rsp), %xmm1
    mulsd   %xmm8, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm9, %xmm0
    movsd   %xmm0, 32(%r15)
    jmp     .Lnext

/* ================================================================== */
.Lflux_eq_FL:
    leaq    240(%rsp), %rsi
    jmp     .Lcopy_flux
.Lflux_eq_FR:
    leaq    280(%rsp), %rsi
.Lcopy_flux:
    movupd  (%rsi), %xmm0
    movupd  %xmm0, (%r15)
    movupd  16(%rsi), %xmm0
    movupd  %xmm0, 16(%r15)
    movsd   32(%rsi), %xmm0
    movsd   %xmm0, 32(%r15)
    jmp     .Lnext

/* ---- near-zero density / pressure : all fluxes are zero ---- */
.Lzero:
    pxor    %xmm0, %xmm0
    movsd   %xmm0, 0(%r15)
    movsd   %xmm0, 8(%r15)
    movsd   %xmm0, 16(%r15)
    movsd   %xmm0, 24(%r15)
    movsd   %xmm0, 32(%r15)

.Lnext:
    addq    $56, %r12
    addq    $56, %r13
    addq    $8, %r14
    addq    $40, %r15
    decq    %rbx
    jnz     .Lface

    addq    $384, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   spark_riemann, .-spark_riemann

    .section .rodata
    .align 8
.LC_half:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
