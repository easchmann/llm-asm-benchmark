/*
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny,
 *                    double *flux)
 *
 * System V ABI: rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid,
 *               xmm0=tiny, r9=flux
 *
 * Face f (0..n) lies between cells f-1 and f:
 *   L = qp of cell f-1  -> qp[7*f .. 7*f+6]
 *   R = qm of cell f    -> qm[7*(f+1) .. 7*(f+1)+6]
 *   shock cells f-1, f  -> shock[f], shock[f+1]
 */

    .equ  DF_RHO_L,   0
    .equ  DF_RHO_R,   8
    .equ  DF_U_L,     16
    .equ  DF_U_R,     24
    .equ  DF_V_L,     32
    .equ  DF_V_R,     40
    .equ  DF_W_L,     48
    .equ  DF_W_R,     56
    .equ  DF_P_L,     64
    .equ  DF_P_R,     72
    .equ  DF_GAMMA_L, 80
    .equ  DF_GAMMA_R, 88
    .equ  DF_RE_L,    96
    .equ  DF_RE_R,    104
    .equ  DF_C_L,     112
    .equ  DF_C_R,     120
    .equ  DF_SL,      128
    .equ  DF_SR,      136

    .equ  DF_UL,      144
    .equ  DF_UR,      192
    .equ  DF_FL,      240
    .equ  DF_FR,      288
    .equ  DF_QS,      336
    .equ  DF_PS,      344
    .equ  DF_TINY,    352

    .equ  DF_STSIZE,  384

    .section .rodata
    .align 8
.LChalf:
    .double 0.5

    .text

/*
 * Compute E_K, U_K and F_K for one side.
 * The side's state is stored with stride-16 layout starting at BASE:
 *   BASE+0=rho, BASE+16=u, BASE+32=v, BASE+48=w, BASE+64=p,
 *   BASE+80=gamma, BASE+96=re
 */
.macro CALC_SIDE BASE, UOFF, FOFF
    vmovsd  \BASE(%rsp),     %xmm1        /* rho */
    vmovsd  \BASE+16(%rsp),  %xmm2        /* u   */
    vmovsd  \BASE+32(%rsp),  %xmm3        /* v   */
    vmovsd  \BASE+48(%rsp),  %xmm4        /* w   */
    vmovsd  \BASE+64(%rsp),  %xmm5        /* p   */
    vmovsd  \BASE+96(%rsp),  %xmm6        /* re  */

    /* E = 0.5*rho*(u^2+v^2+w^2) + re */
    vmulsd  %xmm2, %xmm2, %xmm7
    vmulsd  %xmm3, %xmm3, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vmulsd  %xmm4, %xmm4, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7           /* u^2+v^2+w^2 */
    vmulsd  .LChalf(%rip), %xmm1, %xmm8   /* 0.5*rho */
    vmulsd  %xmm7, %xmm8, %xmm8
    vaddsd  %xmm6, %xmm8, %xmm8           /* E */

    vmulsd  %xmm1, %xmm2, %xmm9           /* rho*u */
    vmulsd  %xmm1, %xmm3, %xmm10          /* rho*v */
    vmulsd  %xmm1, %xmm4, %xmm11          /* rho*w */

    /* U = (rho, rho*u, rho*v, rho*w, E) */
    vmovsd  %xmm1,  \UOFF(%rsp)
    vmovsd  %xmm9,  \UOFF+8(%rsp)
    vmovsd  %xmm10, \UOFF+16(%rsp)
    vmovsd  %xmm11, \UOFF+24(%rsp)
    vmovsd  %xmm8,  \UOFF+32(%rsp)

    /* F = (rho*u, rho*u*u + p, rho*u*v, rho*u*w, (E+p)*u) */
    vmovsd  %xmm9, \FOFF(%rsp)

    vmulsd  %xmm2, %xmm9, %xmm12
    vaddsd  %xmm5, %xmm12, %xmm12
    vmovsd  %xmm12, \FOFF+8(%rsp)

    vmulsd  %xmm3, %xmm9, %xmm12
    vmovsd  %xmm12, \FOFF+16(%rsp)

    vmulsd  %xmm4, %xmm9, %xmm12
    vmovsd  %xmm12, \FOFF+24(%rsp)

    vaddsd  %xmm5, %xmm8, %xmm12
    vmulsd  %xmm2, %xmm12, %xmm12
    vmovsd  %xmm12, \FOFF+32(%rsp)
.endm


    .globl  spark_riemann
    .type   spark_riemann, @function
spark_riemann:
    subq    $DF_STSIZE, %rsp
    vmovsd  %xmm0, DF_TINY(%rsp)          /* save tiny */

    leaq    1(%rdi), %r10                 /* number of faces: n+1 */
    movq    %rdx, %rax                    /* &qp[7*f]     (L state, cell f-1) */
    leaq    56(%rsi), %r11                /* &qm[7*(f+1)] (R state, cell f)   */

.Lface_loop:
    /* load L state = qp of cell f-1 */
    vmovsd  0(%rax),  %xmm1
    vmovsd  %xmm1, DF_RHO_L(%rsp)
    vmovsd  8(%rax),  %xmm1
    vmovsd  %xmm1, DF_U_L(%rsp)
    vmovsd  16(%rax), %xmm1
    vmovsd  %xmm1, DF_V_L(%rsp)
    vmovsd  24(%rax), %xmm1
    vmovsd  %xmm1, DF_W_L(%rsp)
    vmovsd  32(%rax), %xmm1
    vmovsd  %xmm1, DF_P_L(%rsp)
    vmovsd  40(%rax), %xmm1
    vmovsd  %xmm1, DF_GAMMA_L(%rsp)
    vmovsd  48(%rax), %xmm1
    vmovsd  %xmm1, DF_RE_L(%rsp)

    /* load R state = qm of cell f */
    vmovsd  0(%r11),  %xmm1
    vmovsd  %xmm1, DF_RHO_R(%rsp)
    vmovsd  8(%r11),  %xmm1
    vmovsd  %xmm1, DF_U_R(%rsp)
    vmovsd  16(%r11), %xmm1
    vmovsd  %xmm1, DF_V_R(%rsp)
    vmovsd  24(%r11), %xmm1
    vmovsd  %xmm1, DF_W_R(%rsp)
    vmovsd  32(%r11), %xmm1
    vmovsd  %xmm1, DF_P_R(%rsp)
    vmovsd  40(%r11), %xmm1
    vmovsd  %xmm1, DF_GAMMA_R(%rsp)
    vmovsd  48(%r11), %xmm1
    vmovsd  %xmm1, DF_RE_R(%rsp)

    /* if any of rho_L,rho_R,p_L,p_R satisfies 0 < x < tiny -> zero flux */
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  DF_RHO_L(%rsp), %xmm2
    vucomisd %xmm1, %xmm2                 /* x vs 0 */
    jbe     .Lnt1                         /* x <= 0: not in (0,tiny) */
    vucomisd DF_TINY(%rsp), %xmm2         /* x vs tiny */
    jb      .Lzero_flux                   /* x < tiny */
.Lnt1:
    vmovsd  DF_RHO_R(%rsp), %xmm2
    vucomisd %xmm1, %xmm2
    jbe     .Lnt2
    vucomisd DF_TINY(%rsp), %xmm2
    jb      .Lzero_flux
.Lnt2:
    vmovsd  DF_P_L(%rsp), %xmm2
    vucomisd %xmm1, %xmm2
    jbe     .Lnt3
    vucomisd DF_TINY(%rsp), %xmm2
    jb      .Lzero_flux
.Lnt3:
    vmovsd  DF_P_R(%rsp), %xmm2
    vucomisd %xmm1, %xmm2
    jbe     .Lnt4
    vucomisd DF_TINY(%rsp), %xmm2
    jb      .Lzero_flux
.Lnt4:

    /* c = sqrt(gamma*p/rho) */
    vmovsd  DF_GAMMA_L(%rsp), %xmm1
    vmulsd  DF_P_L(%rsp), %xmm1, %xmm1
    vdivsd  DF_RHO_L(%rsp), %xmm1, %xmm1
    vsqrtsd %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, DF_C_L(%rsp)

    vmovsd  DF_GAMMA_R(%rsp), %xmm1
    vmulsd  DF_P_R(%rsp), %xmm1, %xmm1
    vdivsd  DF_RHO_R(%rsp), %xmm1, %xmm1
    vsqrtsd %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, DF_C_R(%rsp)

    /* SL = min(u_L - c_L, u_R - c_R) */
    vmovsd  DF_U_L(%rsp), %xmm1
    vsubsd  DF_C_L(%rsp), %xmm1, %xmm1
    vmovsd  DF_U_R(%rsp), %xmm2
    vsubsd  DF_C_R(%rsp), %xmm2, %xmm2
    vminsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, DF_SL(%rsp)

    /* SR = max(u_L + c_L, u_R + c_R) */
    vmovsd  DF_U_L(%rsp), %xmm1
    vaddsd  DF_C_L(%rsp), %xmm1, %xmm1
    vmovsd  DF_U_R(%rsp), %xmm2
    vaddsd  DF_C_R(%rsp), %xmm2, %xmm2
    vmaxsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, DF_SR(%rsp)

    CALC_SIDE DF_RHO_L, DF_UL, DF_FL
    CALC_SIDE DF_RHO_R, DF_UR, DF_FR

    /* hybrid && (shock[f-1] || shock[f]) -> HLLE */
    testq   %r8, %r8
    jz      .Lhllc
    movq    (%rcx), %rdi
    orq     8(%rcx), %rdi
    jnz     .Lhlle


/* ------------------------------- HLLC ------------------------------- */
.Lhllc:
    vxorpd  %xmm1, %xmm1, %xmm1

    /* if SL >= 0: F = F_L */
    vmovsd  DF_SL(%rsp), %xmm2
    vucomisd %xmm1, %xmm2
    jae     .Lcopy_fl

    /*
     * qs = (rho_R*u_R*(SR-u_R) - rho_L*u_L*(SL-u_L) + p_L - p_R)
     *      / (rho_R*(SR-u_R) - rho_L*(SL-u_L))
     */
    vmovsd  DF_RHO_R(%rsp), %xmm2
    vmulsd  DF_U_R(%rsp), %xmm2, %xmm2    /* rho_R*u_R */
    vmovsd  DF_SR(%rsp), %xmm3
    vsubsd  DF_U_R(%rsp), %xmm3, %xmm3    /* SR-u_R */
    vmulsd  %xmm3, %xmm2, %xmm2           /* A = rho_R*u_R*(SR-u_R) */

    vmovsd  DF_RHO_L(%rsp), %xmm4
    vmulsd  DF_U_L(%rsp), %xmm4, %xmm4    /* rho_L*u_L */
    vmovsd  DF_SL(%rsp), %xmm5
    vsubsd  DF_U_L(%rsp), %xmm5, %xmm5    /* SL-u_L */
    vmulsd  %xmm5, %xmm4, %xmm4           /* B = rho_L*u_L*(SL-u_L) */

    vsubsd  %xmm4, %xmm2, %xmm2           /* A-B */
    vaddsd  DF_P_L(%rsp), %xmm2, %xmm2    /* +p_L */
    vsubsd  DF_P_R(%rsp), %xmm2, %xmm2    /* -p_R */

    vmovsd  DF_RHO_R(%rsp), %xmm4
    vmovsd  DF_SR(%rsp), %xmm5
    vsubsd  DF_U_R(%rsp), %xmm5, %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4           /* rho_R*(SR-u_R) */
    vmovsd  DF_RHO_L(%rsp), %xmm5
    vmovsd  DF_SL(%rsp), %xmm6
    vsubsd  DF_U_L(%rsp), %xmm6, %xmm6
    vmulsd  %xmm6, %xmm5, %xmm5           /* rho_L*(SL-u_L) */
    vsubsd  %xmm5, %xmm4, %xmm4

    vdivsd  %xmm4, %xmm2, %xmm2           /* qs */
    vmovsd  %xmm2, DF_QS(%rsp)

    /* ps = rho_L*(SL-u_L)*(qs-u_L) + p_L */
    vmovsd  DF_RHO_L(%rsp), %xmm4
    vmovsd  DF_SL(%rsp), %xmm5
    vsubsd  DF_U_L(%rsp), %xmm5, %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4           /* rho_L*(SL-u_L) */
    vsubsd  DF_U_L(%rsp), %xmm2, %xmm5    /* qs-u_L */
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  DF_P_L(%rsp), %xmm4, %xmm4
    vmovsd  %xmm4, DF_PS(%rsp)

    /* choose the star region */
    vmovsd  DF_QS(%rsp), %xmm2
    vucomisd %xmm1, %xmm2
    jae     .Lsel_left                    /* qs >= 0: K=L, S=SL */
    vmovsd  DF_SR(%rsp), %xmm2
    vucomisd %xmm1, %xmm2
    jae     .Lsel_right                   /* SR >= 0: K=R, S=SR */
    jmp     .Lcopy_fr                     /* else F = F_R */

.Lsel_left:
    vmovsd  DF_SL(%rsp), %xmm0
    leaq    DF_RHO_L(%rsp), %rdi
    leaq    DF_UL(%rsp), %rsi
    leaq    DF_FL(%rsp), %rdx
    jmp     .Lstar

.Lsel_right:
    vmovsd  DF_SR(%rsp), %xmm0
    leaq    DF_RHO_R(%rsp), %rdi
    leaq    DF_UR(%rsp), %rsi
    leaq    DF_FR(%rsp), %rdx

.Lstar:
    /* xmm0=S, rdi -> (rho,u,v,w,p) of K, rsi -> U_K, rdx -> F_K */
    vmovsd  DF_QS(%rsp), %xmm1            /* qs */
    vsubsd  %xmm1, %xmm0, %xmm2           /* d = S - qs */
    vsubsd  16(%rdi), %xmm0, %xmm3        /* a = S - u_K */
    vmovsd  0(%rdi), %xmm5                /* rho_K */

    /* component 0: Us = rho_K*(S-u_K)/d */
    vmulsd  %xmm3, %xmm5, %xmm4           /* rho_K*a */
    vdivsd  %xmm2, %xmm4, %xmm4           /* Us0 */
    vsubsd  0(%rsi), %xmm4, %xmm6
    vmulsd  %xmm6, %xmm0, %xmm6
    vaddsd  0(%rdx), %xmm6, %xmm6
    vmovsd  %xmm6, 0(%r9)

    /* component 1: Us = rho_K*(S-u_K)/d * qs */
    vmulsd  %xmm1, %xmm4, %xmm6           /* Us0 * qs */
    vsubsd  8(%rsi), %xmm6, %xmm6
    vmulsd  %xmm6, %xmm0, %xmm6
    vaddsd  8(%rdx), %xmm6, %xmm6
    vmovsd  %xmm6, 8(%r9)

    /* component 2: Us = rho_K*v_K*(S-u_K)/d */
    vmulsd  32(%rdi), %xmm5, %xmm6        /* rho_K*v_K */
    vmulsd  %xmm3, %xmm6, %xmm6           /* *a */
    vdivsd  %xmm2, %xmm6, %xmm6
    vsubsd  16(%rsi), %xmm6, %xmm6
    vmulsd  %xmm6, %xmm0, %xmm6
    vaddsd  16(%rdx), %xmm6, %xmm6
    vmovsd  %xmm6, 16(%r9)

    /* component 3: Us = rho_K*w_K*(S-u_K)/d */
    vmulsd  48(%rdi), %xmm5, %xmm6        /* rho_K*w_K */
    vmulsd  %xmm3, %xmm6, %xmm6           /* *a */
    vdivsd  %xmm2, %xmm6, %xmm6
    vsubsd  24(%rsi), %xmm6, %xmm6
    vmulsd  %xmm6, %xmm0, %xmm6
    vaddsd  24(%rdx), %xmm6, %xmm6
    vmovsd  %xmm6, 24(%r9)

    /* component 4: Us = E_K*(S-u_K)/d + (ps*qs - p_K*u_K)/d */
    vmovsd  32(%rsi), %xmm6               /* E_K */
    vmulsd  %xmm3, %xmm6, %xmm6           /* E_K*a */
    vdivsd  %xmm2, %xmm6, %xmm6
    vmovsd  DF_PS(%rsp), %xmm7
    vmulsd  %xmm1, %xmm7, %xmm7           /* ps*qs */
    vmovsd  64(%rdi), %xmm8               /* p_K */
    vmulsd  16(%rdi), %xmm8, %xmm8        /* p_K*u_K */
    vsubsd  %xmm8, %xmm7, %xmm7
    vdivsd  %xmm2, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6           /* Us4 */
    vsubsd  32(%rsi), %xmm6, %xmm6
    vmulsd  %xmm6, %xmm0, %xmm6
    vaddsd  32(%rdx), %xmm6, %xmm6
    vmovsd  %xmm6, 32(%r9)
    jmp     .Lnext_face


/* ------------------------------- HLLE ------------------------------- */
.Lhlle:
    vxorpd  %xmm1, %xmm1, %xmm1

    /* if SL > 0: F = F_L */
    vmovsd  DF_SL(%rsp), %xmm2
    vucomisd %xmm1, %xmm2
    ja      .Lcopy_fl

    /* else if SR < 0: F = F_R */
    vmovsd  DF_SR(%rsp), %xmm2
    vucomisd %xmm1, %xmm2
    jb      .Lcopy_fr

    /* F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL) */
    vbroadcastsd DF_SR(%rsp), %ymm8       /* SR */
    vbroadcastsd DF_SL(%rsp), %ymm9       /* SL */

    /* first four components */
    vmulpd  DF_FL(%rsp), %ymm8, %ymm0     /* SR*F_L */
    vmulpd  DF_FR(%rsp), %ymm9, %ymm1     /* SL*F_R */
    vsubpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm9, %ymm8, %ymm2           /* SR*SL */
    vmovupd DF_UR(%rsp), %ymm3
    vsubpd  DF_UL(%rsp), %ymm3, %ymm3     /* U_R-U_L */
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovsd  DF_SR(%rsp), %xmm4
    vsubsd  DF_SL(%rsp), %xmm4, %xmm4     /* SR-SL */
    vbroadcastsd %xmm4, %ymm5
    vdivpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, 0(%r9)

    /* fifth component */
    vmovsd  DF_FL+32(%rsp), %xmm0
    vmulsd  %xmm8, %xmm0, %xmm0           /* SR*F_L[4] */
    vmovsd  DF_FR+32(%rsp), %xmm1
    vmulsd  %xmm9, %xmm1, %xmm1           /* SL*F_R[4] */
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  DF_UR+32(%rsp), %xmm1
    vsubsd  DF_UL+32(%rsp), %xmm1, %xmm1  /* U_R[4]-U_L[4] */
    vmulsd  %xmm9, %xmm8, %xmm2           /* SR*SL */
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, 32(%r9)
    jmp     .Lnext_face


/* --------------------------- copy/zero cases ------------------------ */
.Lcopy_fl:
    vmovupd DF_FL(%rsp), %ymm0
    vmovupd %ymm0, 0(%r9)
    vmovsd  DF_FL+32(%rsp), %xmm0
    vmovsd  %xmm0, 32(%r9)
    jmp     .Lnext_face

.Lcopy_fr:
    vmovupd DF_FR(%rsp), %ymm0
    vmovupd %ymm0, 0(%r9)
    vmovsd  DF_FR+32(%rsp), %xmm0
    vmovsd  %xmm0, 32(%r9)
    jmp     .Lnext_face

.Lzero_flux:
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, 0(%r9)
    vmovsd  %xmm0, 32(%r9)


.Lnext_face:
    addq    $56, %rax                     /* qp: next cell */
    addq    $56, %r11                     /* qm: next cell */
    addq    $8,  %rcx                     /* shock: next face pair */
    addq    $40, %r9                      /* flux: 5 doubles per face */
    decq    %r10
    jne     .Lface_loop

    addq    $DF_STSIZE, %rsp
    vzeroupper
    ret
    .size spark_riemann, .-spark_riemann

    .section .note.GNU-stack,"",@progbits
