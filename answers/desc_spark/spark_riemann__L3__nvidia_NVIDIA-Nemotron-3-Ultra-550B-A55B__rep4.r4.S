/* spark_riemann implementation for x86-64 (AT&T syntax, GNU assembler) */

.text
.align 16
.globl spark_riemann
.type spark_riemann, @function

/* Stack frame offsets (relative to %rbp) */
.set LEFT_STATE,    -56     /* 7 doubles */
.set RIGHT_STATE,   -112    /* 7 doubles */
.set CONS_L,        -152    /* 5 doubles */
.set CONS_R,        -192    /* 5 doubles */
.set FLUX_L,        -232    /* 5 doubles */
.set FLUX_R,        -272    /* 5 doubles */
.set TMP_CSL,       -280    /* cL */
.set TMP_CSR,       -288    /* cR */
.set TMP_SL,        -296    /* SL */
.set TMP_SR,        -304    /* SR */
.set TMP_QS,        -312    /* qs */
.set TMP_PS,        -320    /* ps */
.set TMP_R,         -328    /* r */
.set TMP_S,         -336    /* S */
.set TMP_SRSL,      -344    /* SR*SL */
.set TMP_SRMSL,     -352    /* SR-SL */
.set TMP_TINY,      -360    /* tiny */
.set STACK_SIZE,    368     /* multiple of 16 */

spark_riemann:
    /* Prologue: save callee-saved registers and set up frame */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $STACK_SIZE, %rsp

    /* Save arguments in callee-saved registers */
    movq    %rdi, %r12        /* n */
    movq    %rsi, %r13        /* qm */
    movq    %rdx, %r14        /* qp */
    movq    %rcx, %r15        /* shock */
    movq    %r8, %rbx         /* hybrid */
    /* flux is in %r9 (caller-saved) */
    /* tiny is in %xmm0 */
    movsd   %xmm0, TMP_TINY(%rbp)

    /* Initialize loop index f = 0 */
    xorl    %eax, %eax
    movq    %rax, %r10        /* r10 = f */

.loop_face:
    /* Check if f > n */
    cmpq    %r12, %r10
    jg      .loop_end

    /* ------------------------------------------------------------
     * Load left state (cell f-1 right face) from qp + 7*f
     * ------------------------------------------------------------ */
    movq    %r10, %rax
    imulq   $56, %rax                 /* 56*f */
    movq    %r14, %rsi
    addq    %rax, %rsi                /* rsi = qp + 56*f */
    movsd   (%rsi), %xmm1             /* rhoL */
    movsd   8(%rsi), %xmm2            /* uL */
    movsd   16(%rsi), %xmm3           /* vL */
    movsd   24(%rsi), %xmm4           /* wL */
    movsd   32(%rsi), %xmm5           /* pL */
    movsd   40(%rsi), %xmm6           /* gammaL */
    movsd   48(%rsi), %xmm7           /* eintL */
    movsd   %xmm1, LEFT_STATE(%rbp)
    movsd   %xmm2, LEFT_STATE+8(%rbp)
    movsd   %xmm3, LEFT_STATE+16(%rbp)
    movsd   %xmm4, LEFT_STATE+24(%rbp)
    movsd   %xmm5, LEFT_STATE+32(%rbp)
    movsd   %xmm6, LEFT_STATE+40(%rbp)
    movsd   %xmm7, LEFT_STATE+48(%rbp)

    /* ------------------------------------------------------------
     * Load right state (cell f left face) from qm + 7*(f+1)
     * ------------------------------------------------------------ */
    leaq    56(%rax), %rax            /* 56*(f+1) */
    movq    %r13, %rdi
    addq    %rax, %rdi                /* rdi = qm + 56*(f+1) */
    movsd   (%rdi), %xmm8             /* rhoR */
    movsd   8(%rdi), %xmm9            /* uR */
    movsd   16(%rdi), %xmm10          /* vR */
    movsd   24(%rdi), %xmm11          /* wR */
    movsd   32(%rdi), %xmm12          /* pR */
    movsd   40(%rdi), %xmm13          /* gammaR */
    movsd   48(%rdi), %xmm14          /* eintR */
    movsd   %xmm8, RIGHT_STATE(%rbp)
    movsd   %xmm9, RIGHT_STATE+8(%rbp)
    movsd   %xmm10, RIGHT_STATE+16(%rbp)
    movsd   %xmm11, RIGHT_STATE+24(%rbp)
    movsd   %xmm12, RIGHT_STATE+32(%rbp)
    movsd   %xmm13, RIGHT_STATE+40(%rbp)
    movsd   %xmm14, RIGHT_STATE+48(%rbp)

    /* ------------------------------------------------------------
     * Load shock flags for cell f-1 (index f) and cell f (index f+1)
     * ------------------------------------------------------------ */
    movq    %r15, %rax                /* shock base */
    movq    (%rax,%r10,8), %r11       /* shock[f] */
    movq    8(%rax,%r10,8), %rax      /* shock[f+1] */

    /* ------------------------------------------------------------
     * Tiny check: if any density or pressure < tiny (and >0)
     * ------------------------------------------------------------ */
    movsd   TMP_TINY(%rbp), %xmm0
    movsd   LEFT_STATE(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    ja      .tiny_fail                /* tiny > rhoL -> rhoL < tiny */
    movsd   RIGHT_STATE(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    ja      .tiny_fail
    movsd   LEFT_STATE+32(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    ja      .tiny_fail
    movsd   RIGHT_STATE+32(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    ja      .tiny_fail
    jmp     .compute_waves

.tiny_fail:
    /* Zero flux for this face */
    movq    %r10, %rax
    imulq   $40, %rax
    addq    %r9, %rax                 /* flux + 40*f */
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rax)
    movsd   %xmm0, 8(%rax)
    movsd   %xmm0, 16(%rax)
    movsd   %xmm0, 24(%rax)
    movsd   %xmm0, 32(%rax)
    jmp     .next_face

.compute_waves:
    /* ------------------------------------------------------------
     * Reload states into registers for computation
     * ------------------------------------------------------------ */
    movsd   LEFT_STATE(%rbp), %xmm1       /* rhoL */
    movsd   LEFT_STATE+8(%rbp), %xmm2     /* uL */
    movsd   LEFT_STATE+16(%rbp), %xmm3    /* vL */
    movsd   LEFT_STATE+24(%rbp), %xmm4    /* wL */
    movsd   LEFT_STATE+32(%rbp), %xmm5    /* pL */
    movsd   LEFT_STATE+40(%rbp), %xmm6    /* gammaL */
    movsd   LEFT_STATE+48(%rbp), %xmm7    /* eintL */

    movsd   RIGHT_STATE(%rbp), %xmm8      /* rhoR */
    movsd   RIGHT_STATE+8(%rbp), %xmm9    /* uR */
    movsd   RIGHT_STATE+16(%rbp), %xmm10  /* vR */
    movsd   RIGHT_STATE+24(%rbp), %xmm11  /* wR */
    movsd   RIGHT_STATE+32(%rbp), %xmm12  /* pR */
    movsd   RIGHT_STATE+40(%rbp), %xmm13  /* gammaR */
    movsd   RIGHT_STATE+48(%rbp), %xmm14  /* eintR */

    /* Compute cL = sqrt(gammaL * pL / rhoL) */
    mulsd   %xmm5, %xmm6
    divsd   %xmm1, %xmm6
    sqrtsd  %xmm6, %xmm6
    movsd   %xmm6, TMP_CSL(%rbp)

    /* Compute cR = sqrt(gammaR * pR / rhoR) */
    mulsd   %xmm12, %xmm13
    divsd   %xmm8, %xmm13
    sqrtsd  %xmm13, %xmm13
    movsd   %xmm13, TMP_CSR(%rbp)

    /* Compute kinetic energy per volume: 0.5 * rho * (u^2+v^2+w^2) */
    movsd   .LC0(%rip), %xmm0             /* 0.5 */

    /* Left total energy E_L */
    mulsd   %xmm2, %xmm2                  /* uL^2 */
    mulsd   %xmm3, %xmm3                  /* vL^2 */
    mulsd   %xmm4, %xmm4                  /* wL^2 */
    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2
    mulsd   %xmm1, %xmm2                  /* rhoL * sum_sq */
    mulsd   %xmm0, %xmm2                  /* 0.5 * ... */
    addsd   %xmm7, %xmm2                  /* + eintL */
    movsd   %xmm2, CONS_L+32(%rbp)        /* E_L */

    /* Right total energy E_R */
    mulsd   %xmm9, %xmm9
    mulsd   %xmm10, %xmm10
    mulsd   %xmm11, %xmm11
    addsd   %xmm10, %xmm9
    addsd   %xmm11, %xmm9
    mulsd   %xmm8, %xmm9
    mulsd   %xmm0, %xmm9
    addsd   %xmm14, %xmm9
    movsd   %xmm9, CONS_R+32(%rbp)        /* E_R */

    /* Conserved vectors: [rho, rho*u, rho*v, rho*w, E] */
    /* Left */
    movsd   %xmm1, CONS_L(%rbp)           /* rhoL */
    movsd   LEFT_STATE+8(%rbp), %xmm2     /* uL */
    movsd   LEFT_STATE+16(%rbp), %xmm3    /* vL */
    movsd   LEFT_STATE+24(%rbp), %xmm4    /* wL */
    mulsd   %xmm1, %xmm2                  /* rhoL*uL */
    mulsd   %xmm1, %xmm3                  /* rhoL*vL */
    mulsd   %xmm1, %xmm4                  /* rhoL*wL */
    movsd   %xmm2, CONS_L+8(%rbp)
    movsd   %xmm3, CONS_L+16(%rbp)
    movsd   %xmm4, CONS_L+24(%rbp)

    /* Right */
    movsd   %xmm8, CONS_R(%rbp)           /* rhoR */
    movsd   RIGHT_STATE+8(%rbp), %xmm9    /* uR */
    movsd   RIGHT_STATE+16(%rbp), %xmm10  /* vR */
    movsd   RIGHT_STATE+24(%rbp), %xmm11  /* wR */
    mulsd   %xmm8, %xmm9
    mulsd   %xmm8, %xmm10
    mulsd   %xmm8, %xmm11
    movsd   %xmm9, CONS_R+8(%rbp)
    movsd   %xmm10, CONS_R+16(%rbp)
    movsd   %xmm11, CONS_R+24(%rbp)

    /* Physical fluxes: [rho*u, rho*u^2+p, rho*u*v, rho*u*w, (E+p)*u] */
    /* Left */
    movsd   CONS_L+8(%rbp), %xmm2         /* rhoL*uL */
    movsd   %xmm2, FLUX_L(%rbp)           /* flux[0] */
    movsd   LEFT_STATE+8(%rbp), %xmm3     /* uL */
    mulsd   %xmm3, %xmm3                  /* uL^2 */
    mulsd   LEFT_STATE(%rbp), %xmm3       /* rhoL*uL^2 */
    addsd   LEFT_STATE+32(%rbp), %xmm3    /* + pL */
    movsd   %xmm3, FLUX_L+8(%rbp)         /* flux[1] */
    movsd   LEFT_STATE+16(%rbp), %xmm4    /* vL */
    mulsd   %xmm2, %xmm4                  /* rhoL*uL*vL */
    movsd   %xmm4, FLUX_L+16(%rbp)        /* flux[2] */
    movsd   LEFT_STATE+24(%rbp), %xmm4    /* wL */
    mulsd   %xmm2, %xmm4                  /* rhoL*uL*wL */
    movsd   %xmm4, FLUX_L+24(%rbp)        /* flux[3] */
    movsd   CONS_L+32(%rbp), %xmm4        /* E_L */
    addsd   LEFT_STATE+32(%rbp), %xmm4    /* E_L + pL */
    mulsd   LEFT_STATE+8(%rbp), %xmm4     /* * uL */
    movsd   %xmm4, FLUX_L+32(%rbp)        /* flux[4] */

    /* Right */
    movsd   CONS_R+8(%rbp), %xmm9         /* rhoR*uR */
    movsd   %xmm9, FLUX_R(%rbp)
    movsd   RIGHT_STATE+8(%rbp), %xmm10   /* uR */
    mulsd   %xmm10, %xmm10
    mulsd   RIGHT_STATE(%rbp), %xmm10
    addsd   RIGHT_STATE+32(%rbp), %xmm10
    movsd   %xmm10, FLUX_R+8(%rbp)
    movsd   RIGHT_STATE+16(%rbp), %xmm11  /* vR */
    mulsd   %xmm9, %xmm11
    movsd   %xmm11, FLUX_R+16(%rbp)
    movsd   RIGHT_STATE+24(%rbp), %xmm11  /* wR */
    mulsd   %xmm9, %xmm11
    movsd   %xmm11, FLUX_R+24(%rbp)
    movsd   CONS_R+32(%rbp), %xmm11       /* E_R */
    addsd   RIGHT_STATE+32(%rbp), %xmm11
    mulsd   RIGHT_STATE+8(%rbp), %xmm11
    movsd   %xmm11, FLUX_R+32(%rbp)

    /* ------------------------------------------------------------
     * Compute wave speeds SL, SR
     * SL = min(uL - cL, uR - cR)
     * SR = max(uL + cL, uR + cR)
     * ------------------------------------------------------------ */
    movsd   LEFT_STATE+8(%rbp), %xmm1     /* uL */
    movsd   TMP_CSL(%rbp), %xmm2          /* cL */
    subsd   %xmm2, %xmm1                  /* uL - cL */
    movsd   %xmm1, TMP_SL(%rbp)

    movsd   RIGHT_STATE+8(%rbp), %xmm1    /* uR */
    movsd   TMP_CSR(%rbp), %xmm2          /* cR */
    subsd   %xmm2, %xmm1                  /* uR - cR */
    ucomisd TMP_SL(%rbp), %xmm1           /* compare TMP_SL with uR-cR */
    jbe     .sl_done
    movsd   %xmm1, TMP_SL(%rbp)
.sl_done:

    movsd   LEFT_STATE+8(%rbp), %xmm1
    movsd   TMP_CSL(%rbp), %xmm2
    addsd   %xmm2, %xmm1                  /* uL + cL */
    movsd   %xmm1, TMP_SR(%rbp)

    movsd   RIGHT_STATE+8(%rbp), %xmm1
    movsd   TMP_CSR(%rbp), %xmm2
    addsd   %xmm2, %xmm1                  /* uR + cR */
    ucomisd TMP_SR(%rbp), %xmm1           /* compare uR+cR with TMP_SR */
    jbe     .sr_done
    movsd   %xmm1, TMP_SR(%rbp)
.sr_done:

    /* ------------------------------------------------------------
     * Decide HLLE vs HLLC
     * ------------------------------------------------------------ */
    testq   %rbx, %rbx          /* hybrid */
    jz      .hllc
    testq   %r11, %r11          /* shock[f] */
    jnz     .hlle
    testq   %rax, %rax          /* shock[f+1] */
    jnz     .hlle
    jmp     .hllc

.hlle:
    /* ------------------------------------------------------------
     * HLLE flux
     * ------------------------------------------------------------ */
    movsd   TMP_SL(%rbp), %xmm1
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm1
    ja      .hlle_left            /* SL > 0 */

    movsd   TMP_SR(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    ja      .hlle_right           /* SR < 0 */

    /* HLLE flux = (SR*FL - SL*FR + SR*SL*(CR - CL)) / (SR - SL) */
    /* Precompute SR*SL and SR-SL */
    movsd   TMP_SR(%rbp), %xmm13  /* SR */
    movsd   TMP_SL(%rbp), %xmm14  /* SL */
    movsd   %xmm13, %xmm15
    mulsd   %xmm14, %xmm15        /* SR*SL */
    movsd   %xmm15, TMP_SRSL(%rbp)
    subsd   %xmm14, %xmm13        /* SR - SL */
    movsd   %xmm13, TMP_SRMSL(%rbp)

    movq    $0, %rcx              /* component index */
.hlle_loop:
    /* Load FL, FR, CL, CR for this component */
    movsd   FLUX_L(%rbp,%rcx,8), %xmm5
    movsd   FLUX_R(%rbp,%rcx,8), %xmm6
    movsd   CONS_L(%rbp,%rcx,8), %xmm7
    movsd   CONS_R(%rbp,%rcx,8), %xmm8

    /* Compute SR*FL - SL*FR */
    movsd   TMP_SR(%rbp), %xmm9
    mulsd   %xmm5, %xmm9
    movsd   TMP_SL(%rbp), %xmm10
    mulsd   %xmm6, %xmm10
    subsd   %xmm10, %xmm9

    /* Compute SR*SL*(CR - CL) */
    subsd   %xmm7, %xmm8
    mulsd   TMP_SRSL(%rbp), %xmm8
    addsd   %xmm8, %xmm9

    /* Divide by (SR - SL) */
    divsd   TMP_SRMSL(%rbp), %xmm9

    /* Store result */
    movq    %r10, %rax
    imulq   $40, %rax
    addq    %r9, %rax
    movsd   %xmm9, (%rax,%rcx,8)

    incq    %rcx
    cmpq    $5, %rcx
    jne     .hlle_loop

    jmp     .next_face

.hlle_left:
    /* flux = left physical flux */
    movq    %r10, %rax
    imulq   $40, %rax
    addq    %r9, %rax
    movsd   FLUX_L(%rbp), %xmm0
    movsd   FLUX_L+8(%rbp), %xmm1
    movsd   FLUX_L+16(%rbp), %xmm2
    movsd   FLUX_L+24(%rbp), %xmm3
    movsd   FLUX_L+32(%rbp), %xmm4
    movsd   %xmm0, (%rax)
    movsd   %xmm1, 8(%rax)
    movsd   %xmm2, 16(%rax)
    movsd   %xmm3, 24(%rax)
    movsd   %xmm4, 32(%rax)
    jmp     .next_face

.hlle_right:
    /* flux = right physical flux */
    movq    %r10, %rax
    imulq   $40, %rax
    addq    %r9, %rax
    movsd   FLUX_R(%rbp), %xmm0
    movsd   FLUX_R+8(%rbp), %xmm1
    movsd   FLUX_R+16(%rbp), %xmm2
    movsd   FLUX_R+24(%rbp), %xmm3
    movsd   FLUX_R+32(%rbp), %xmm4
    movsd   %xmm0, (%rax)
    movsd   %xmm1, 8(%rax)
    movsd   %xmm2, 16(%rax)
    movsd   %xmm3, 24(%rax)
    movsd   %xmm4, 32(%rax)
    jmp     .next_face

.hllc:
    /* ------------------------------------------------------------
     * HLLC flux
     * ------------------------------------------------------------ */
    movsd   TMP_SL(%rbp), %xmm1
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm1
    jae     .hllc_left_flux       /* SL >= 0 */

    /* Compute qs */
    movsd   LEFT_STATE(%rbp), %xmm1        /* rhoL */
    movsd   LEFT_STATE+8(%rbp), %xmm2      /* uL */
    movsd   LEFT_STATE+32(%rbp), %xmm3     /* pL */
    movsd   RIGHT_STATE(%rbp), %xmm4       /* rhoR */
    movsd   RIGHT_STATE+8(%rbp), %xmm5     /* uR */
    movsd   RIGHT_STATE+32(%rbp), %xmm6    /* pR */
    movsd   TMP_SL(%rbp), %xmm7            /* SL */
    movsd   TMP_SR(%rbp), %xmm8            /* SR */

    movsd   %xmm8, %xmm9
    subsd   %xmm5, %xmm9                   /* SR - uR */
    movsd   %xmm7, %xmm10
    subsd   %xmm2, %xmm10                  /* SL - uL */

    mulsd   %xmm4, %xmm5                   /* rhoR*uR */
    mulsd   %xmm9, %xmm5                   /* rhoR*uR*(SR-uR) */
    mulsd   %xmm1, %xmm2                   /* rhoL*uL */
    mulsd   %xmm10, %xmm2                  /* rhoL*uL*(SL-uL) */
    subsd   %xmm2, %xmm5
    addsd   %xmm3, %xmm5
    subsd   %xmm6, %xmm5                   /* numerator */

    mulsd   %xmm4, %xmm9                   /* rhoR*(SR-uR) */
    mulsd   %xmm1, %xmm10                  /* rhoL*(SL-uL) */
    subsd   %xmm10, %xmm9                  /* denominator */

    divsd   %xmm9, %xmm5
    movsd   %xmm5, TMP_QS(%rbp)            /* qs */

    /* ps = rhoL*(SL - uL)*(qs - uL) + pL */
    movsd   TMP_SL(%rbp), %xmm7
    movsd   LEFT_STATE+8(%rbp), %xmm2
    subsd   %xmm2, %xmm7                   /* SL - uL */
    movsd   TMP_QS(%rbp), %xmm5
    subsd   %xmm2, %xmm5                   /* qs - uL */
    mulsd   %xmm7, %xmm5
    mulsd   LEFT_STATE(%rbp), %xmm5
    addsd   LEFT_STATE+32(%rbp), %xmm5
    movsd   %xmm5, TMP_PS(%rbp)            /* ps */

    /* Decide side */
    movsd   TMP_QS(%rbp), %xmm5
    ucomisd %xmm0, %xmm5
    jae     .hllc_star_left               /* qs >= 0 -> left side, S = SL */

    movsd   TMP_SR(%rbp), %xmm1
    ucomisd %xmm0, %xmm1                  /* compare SR with 0 */
    jae     .hllc_star_right              /* qs < 0 and SR >= 0 -> right side, S = SR */

    /* SR < 0 -> right physical flux */
    jmp     .hllc_right_flux

.hllc_star_left:
    /* Left side, S = SL */
    movsd   TMP_SL(%rbp), %xmm1
    movsd   %xmm1, TMP_S(%rbp)
    /* Compute star state for left side */
    /* r = (S - u) / (S - qs) */
    movsd   LEFT_STATE+8(%rbp), %xmm2      /* uL */
    movsd   TMP_QS(%rbp), %xmm3            /* qs */
    movsd   TMP_S(%rbp), %xmm4             /* S */
    subsd   %xmm2, %xmm4                   /* S - u */
    movsd   TMP_S(%rbp), %xmm5
    subsd   %xmm3, %xmm5                   /* S - qs */
    divsd   %xmm5, %xmm4                   /* r */
    movsd   %xmm4, TMP_R(%rbp)

    /* Star state components */
    /* rho* = rho * r */
    movsd   LEFT_STATE(%rbp), %xmm5
    mulsd   TMP_R(%rbp), %xmm5
    /* rho*u* = rho * r * qs */
    movsd   TMP_R(%rbp), %xmm6
    mulsd   LEFT_STATE(%rbp), %xmm6
    mulsd   TMP_QS(%rbp), %xmm6
    /* rho*v* = rho*v * r */
    movsd   CONS_L+16(%rbp), %xmm7
    mulsd   TMP_R(%rbp), %xmm7
    /* rho*w* = rho*w * r */
    movsd   CONS_L+24(%rbp), %xmm8
    mulsd   TMP_R(%rbp), %xmm8
    /* E* = E * r + (ps*qs - p*u) / (S - qs) */
    movsd   CONS_L+32(%rbp), %xmm9         /* E */
    mulsd   TMP_R(%rbp), %xmm9
    movsd   TMP_PS(%rbp), %xmm10
    mulsd   TMP_QS(%rbp), %xmm10           /* ps*qs */
    movsd   LEFT_STATE+32(%rbp), %xmm11    /* pL */
    mulsd   LEFT_STATE+8(%rbp), %xmm11     /* p*u */
    subsd   %xmm11, %xmm10
    movsd   TMP_S(%rbp), %xmm11
    subsd   TMP_QS(%rbp), %xmm11           /* S - qs */
    divsd   %xmm11, %xmm10
    addsd   %xmm10, %xmm9

    /* Flux = F_L + S * (U_star - U_L) */
    movsd   TMP_S(%rbp), %xmm10            /* S */
    /* Component 0: mass */
    movsd   FLUX_L(%rbp), %xmm11
    subsd   CONS_L(%rbp), %xmm5            /* rho* - rhoL */
    mulsd   %xmm10, %xmm5
    addsd   %xmm11, %xmm5
    /* Component 1: x-momentum */
    movsd   FLUX_L+8(%rbp), %xmm11
    subsd   CONS_L+8(%rbp), %xmm6
    mulsd   %xmm10, %xmm6
    addsd   %xmm11, %xmm6
    /* Component 2: y-momentum */
    movsd   FLUX_L+16(%rbp), %xmm11
    subsd   CONS_L+16(%rbp), %xmm7
    mulsd   %xmm10, %xmm7
    addsd   %xmm11, %xmm7
    /* Component 3: z-momentum */
    movsd   FLUX_L+24(%rbp), %xmm11
    subsd   CONS_L+24(%rbp), %xmm8
    mulsd   %xmm10, %xmm8
    addsd   %xmm11, %xmm8
    /* Component 4: energy */
    movsd   FLUX_L+32(%rbp), %xmm11
    subsd   CONS_L+32(%rbp), %xmm9
    mulsd   %xmm10, %xmm9
    addsd   %xmm11, %xmm9

    /* Store flux */
    movq    %r10, %rax
    imulq   $40, %rax
    addq    %r9, %rax
    movsd   %xmm5, (%rax)
    movsd   %xmm6, 8(%rax)
    movsd   %xmm7, 16(%rax)
    movsd   %xmm8, 24(%rax)
    movsd   %xmm9, 32(%rax)
    jmp     .next_face

.hllc_star_right:
    /* Right side, S = SR */
    movsd   TMP_SR(%rbp), %xmm1
    movsd   %xmm1, TMP_S(%rbp)
    /* Compute star state for right side */
    /* r = (S - u) / (S - qs) */
    movsd   RIGHT_STATE+8(%rbp), %xmm2     /* uR */
    movsd   TMP_QS(%rbp), %xmm3            /* qs */
    movsd   TMP_S(%rbp), %xmm4             /* S */
    subsd   %xmm2, %xmm4                   /* S - u */
    movsd   TMP_S(%rbp), %xmm5
    subsd   %xmm3, %xmm5                   /* S - qs */
    divsd   %xmm5, %xmm4                   /* r */
    movsd   %xmm4, TMP_R(%rbp)

    /* Star state components */
    /* rho* = rho * r */
    movsd   RIGHT_STATE(%rbp), %xmm5
    mulsd   TMP_R(%rbp), %xmm5
    /* rho*u* = rho * r * qs */
    movsd   TMP_R(%rbp), %xmm6
    mulsd   RIGHT_STATE(%rbp), %xmm6
    mulsd   TMP_QS(%rbp), %xmm6
    /* rho*v* = rho*v * r */
    movsd   CONS_R+16(%rbp), %xmm7
    mulsd   TMP_R(%rbp), %xmm7
    /* rho*w* = rho*w * r */
    movsd   CONS_R+24(%rbp), %xmm8
    mulsd   TMP_R(%rbp), %xmm8
    /* E* = E * r + (ps*qs - p*u) / (S - qs) */
    movsd   CONS_R+32(%rbp), %xmm9         /* E */
    mulsd   TMP_R(%rbp), %xmm9
    movsd   TMP_PS(%rbp), %xmm10
    mulsd   TMP_QS(%rbp), %xmm10           /* ps*qs */
    movsd   RIGHT_STATE+32(%rbp), %xmm11   /* pR */
    mulsd   RIGHT_STATE+8(%rbp), %xmm11    /* p*u */
    subsd   %xmm11, %xmm10
    movsd   TMP_S(%rbp), %xmm11
    subsd   TMP_QS(%rbp), %xmm11           /* S - qs */
    divsd   %xmm11, %xmm10
    addsd   %xmm10, %xmm9

    /* Flux = F_R + S * (U_star - U_R) */
    movsd   TMP_S(%rbp), %xmm10            /* S */
    /* Component 0: mass */
    movsd   FLUX_R(%rbp), %xmm11
    subsd   CONS_R(%rbp), %xmm5
    mulsd   %xmm10, %xmm5
    addsd   %xmm11, %xmm5
    /* Component 1: x-momentum */
    movsd   FLUX_R+8(%rbp), %xmm11
    subsd   CONS_R+8(%rbp), %xmm6
    mulsd   %xmm10, %xmm6
    addsd   %xmm11, %xmm6
    /* Component 2: y-momentum */
    movsd   FLUX_R+16(%rbp), %xmm11
    subsd   CONS_R+16(%rbp), %xmm7
    mulsd   %xmm10, %xmm7
    addsd   %xmm11, %xmm7
    /* Component 3: z-momentum */
    movsd   FLUX_R+24(%rbp), %xmm11
    subsd   CONS_R+24(%rbp), %xmm8
    mulsd   %xmm10, %xmm8
    addsd   %xmm11, %xmm8
    /* Component 4: energy */
    movsd   FLUX_R+32(%rbp), %xmm11
    subsd   CONS_R+32(%rbp), %xmm9
    mulsd   %xmm10, %xmm9
    addsd   %xmm11, %xmm9

    /* Store flux */
    movq    %r10, %rax
    imulq   $40, %rax
    addq    %r9, %rax
    movsd   %xmm5, (%rax)
    movsd   %xmm6, 8(%rax)
    movsd   %xmm7, 16(%rax)
    movsd   %xmm8, 24(%rax)
    movsd   %xmm9, 32(%rax)
    jmp     .next_face

.hllc_left_flux:
    /* SL >= 0 -> left physical flux */
    movq    %r10, %rax
    imulq   $40, %rax
    addq    %r9, %rax
    movsd   FLUX_L(%rbp), %xmm0
    movsd   FLUX_L+8(%rbp), %xmm1
    movsd   FLUX_L+16(%rbp), %xmm2
    movsd   FLUX_L+24(%rbp), %xmm3
    movsd   FLUX_L+32(%rbp), %xmm4
    movsd   %xmm0, (%rax)
    movsd   %xmm1, 8(%rax)
    movsd   %xmm2, 16(%rax)
    movsd   %xmm3, 24(%rax)
    movsd   %xmm4, 32(%rax)
    jmp     .next_face

.hllc_right_flux:
    /* flux = right physical flux */
    movq    %r10, %rax
    imulq   $40, %rax
    addq    %r9, %rax
    movsd   FLUX_R(%rbp), %xmm0
    movsd   FLUX_R+8(%rbp), %xmm1
    movsd   FLUX_R+16(%rbp), %xmm2
    movsd   FLUX_R+24(%rbp), %xmm3
    movsd   FLUX_R+32(%rbp), %xmm4
    movsd   %xmm0, (%rax)
    movsd   %xmm1, 8(%rax)
    movsd   %xmm2, 16(%rax)
    movsd   %xmm3, 24(%rax)
    movsd   %xmm4, 32(%rax)
    jmp     .next_face

.next_face:
    incq    %r10
    jmp     .loop_face

.loop_end:
    /* Epilogue */
    addq    $STACK_SIZE, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

spark_riemann_end:
.size spark_riemann, spark_riemann_end - spark_riemann

.section .rodata
.align 8
.LC0:
    .long 0, 0x3fe00000   /* 0.5 as double */
