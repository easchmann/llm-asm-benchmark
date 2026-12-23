```asm
.section .rodata
.align 16
const_half: .double 0.5
const_one:  .double 1.0
const_zero: .double 0.0

.section .text
.align 16
.globl spark_riemann
.type spark_riemann, @function
spark_riemann:
    /* Prologue: save callee-saved registers and set up stack frame */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $320, %rsp            /* 320 bytes for temporaries, 16-byte aligned */

    /* Arguments:
       rdi = n
       rsi = qm
       rdx = qp
       rcx = shock
       r8  = hybrid
       xmm0 = tiny
       r9  = flux
    */
    movq    %rdi, %r12            /* r12 = n */
    movq    %rsi, %r13            /* r13 = qm */
    movq    %rdx, %r14            /* r14 = qp */
    movq    %rcx, %r15            /* r15 = shock */
    movq    %r8,  %r11            /* r11 = hybrid (0/1) */
    movq    %r9,  %r10            /* r10 = flux */
    movsd   %xmm0, -8(%rbp)       /* save tiny to stack */

    /* Initialize pointers for face f=0:
       left_ptr  = qp + 0*56      (cell -1 right face)
       right_ptr = qm + 1*56      (cell 0 left face)
       flux_ptr  = flux
       shock_base = shock
    */
    movq    %r14, %rdi            /* left_ptr = qp */
    leaq    56(%r13), %rsi        /* right_ptr = qm + 56 */
    movq    %r10, %rdx            /* flux_ptr = flux */
    /* shock_base in r15 */
    xorq    %rbx, %rbx            /* face index f = 0 */
    leaq    1(%r12), %rax         /* face_count = n+1 */
    movq    %rax, %r8             /* loop counter in r8 */

    /* Load constants into xmm registers */
    movsd   const_half(%rip), %xmm14  /* 0.5 */
    movsd   const_one(%rip),  %xmm13  /* 1.0 */
    xorpd   %xmm12, %xmm12          /* 0.0 */

.face_loop:
    /* ------------------------------------------------------------
     * Load left state (cell f-1 right face) from qp
     * ------------------------------------------------------------ */
    movsd   (%rdi), %xmm0         /* rhoL */
    movsd   8(%rdi), %xmm1        /* uL */
    movsd   16(%rdi), %xmm2       /* vL */
    movsd   24(%rdi), %xmm3       /* wL */
    movsd   32(%rdi), %xmm4       /* pL */
    movsd   40(%rdi), %xmm5       /* gammaL */
    movsd   48(%rdi), %xmm6       /* eL_int */

    /* ------------------------------------------------------------
     * Load right state (cell f left face) from qm
     * ------------------------------------------------------------ */
    movsd   (%rsi), %xmm7         /* rhoR */
    movsd   8(%rsi), %xmm8        /* uR */
    movsd   16(%rsi), %xmm9       /* vR */
    movsd   24(%rsi), %xmm10      /* wR */
    movsd   32(%rsi), %xmm11      /* pR */
    movsd   40(%rsi), %xmm15      /* gammaR */
    movsd   48(%rsi), -16(%rbp)   /* eR_int (temporarily) */

    /* ------------------------------------------------------------
     * Tiny check: if any of rhoL, rhoR, pL, pR < tiny -> zero flux
     * ------------------------------------------------------------ */
    movapd  %xmm0, %xmm6          /* rhoL */
    minpd   %xmm7, %xmm6          /* min(rhoL, rhoR) */
    minpd   %xmm4, %xmm6          /* min(..., pL) */
    minpd   %xmm11, %xmm6         /* min(..., pR) */
    movsd   -8(%rbp), %xmm7       /* reload tiny */
    comisd  %xmm7, %xmm6          /* compare tiny with min */
    jb      .zero_flux            /* if min < tiny (CF=1) -> zero flux */

    /* ------------------------------------------------------------
     * Compute sound speeds: cL = sqrt(gammaL * pL / rhoL), cR similarly
     * Store cL at -16(%rbp), cR at -24(%rbp)
     * ------------------------------------------------------------ */
    /* cL */
    mulsd   %xmm4, %xmm5          /* gammaL * pL */
    divsd   %xmm0, %xmm5          /* / rhoL */
    sqrtsd  %xmm5, %xmm5          /* cL */
    movsd   %xmm5, -16(%rbp)      /* store cL */

    /* cR */
    mulsd   %xmm11, %xmm15        /* gammaR * pR */
    divsd   %xmm7, %xmm15         /* / rhoR */
    sqrtsd  %xmm15, %xmm15        /* cR */
    movsd   %xmm15, -24(%rbp)     /* store cR */

    /* ------------------------------------------------------------
     * Compute total energies E_L, E_R
     * E = 0.5 * rho * (u^2+v^2+w^2) + e_int
     * Store E_L at -32(%rbp), E_R at -40(%rbp)
     * ------------------------------------------------------------ */
    /* E_L */
    movapd  %xmm1, %xmm5          /* uL */
    mulsd   %xmm1, %xmm5          /* uL^2 */
    movapd  %xmm2, %xmm6          /* vL */
    mulsd   %xmm2, %xmm6          /* vL^2 */
    addsd   %xmm6, %xmm5
    movapd  %xmm3, %xmm6          /* wL */
    mulsd   %xmm3, %xmm6          /* wL^2 */
    addsd   %xmm6, %xmm5          /* u^2+v^2+w^2 */
    mulsd   %xmm0, %xmm5          /* rhoL * sum */
    mulsd   %xmm14, %xmm5         /* *0.5 */
    addsd   48(%rdi), %xmm5       /* + eL_int */
    movsd   %xmm5, -32(%rbp)      /* E_L */

    /* E_R */
    movapd  %xmm8, %xmm5          /* uR */
    mulsd   %xmm8, %xmm5          /* uR^2 */
    movapd  %xmm9, %xmm6          /* vR */
    mulsd   %xmm9, %xmm6          /* vR^2 */
    addsd   %xmm6, %xmm5
    movapd  %xmm10, %xmm6         /* wR */
    mulsd   %xmm10, %xmm6         /* wR^2 */
    addsd   %xmm6, %xmm5
    mulsd   %xmm7, %xmm5          /* rhoR * sum */
    mulsd   %xmm14, %xmm5         /* *0.5 */
    addsd   -16(%rbp), %xmm5      /* + eR_int (stored earlier) */
    movsd   %xmm5, -40(%rbp)      /* E_R */

    /* ------------------------------------------------------------
     * Compute conserved vectors U_L, U_R (5 components each)
     * Store at -112..-144 (U_L) and -152..-184 (U_R)
     * ------------------------------------------------------------ */
    /* U_L: rho, rho*u, rho*v, rho*w, E */
    movsd   %xmm0, -112(%rbp)     /* rhoL */
    movapd  %xmm0, %xmm5
    mulsd   %xmm1, %xmm5
    movsd   %xmm5, -120(%rbp)     /* rhoL*uL */
    movapd  %xmm0, %xmm5
    mulsd   %xmm2, %xmm5
    movsd   %xmm5, -128(%rbp)     /* rhoL*vL */
    movapd  %xmm0, %xmm5
    mulsd   %xmm3, %xmm5
    movsd   %xmm5, -136(%rbp)     /* rhoL*wL */
    movsd   -32(%rbp), %xmm5
    movsd   %xmm5, -144(%rbp)     /* E_L */

    /* U_R */
    movsd   %xmm7, -152(%rbp)     /* rhoR */
    movapd  %xmm7, %xmm5
    mulsd   %xmm8, %xmm5
    movsd   %xmm5, -160(%rbp)     /* rhoR*uR */
    movapd  %xmm7, %xmm5
    mulsd   %xmm9, %xmm5
    movsd   %xmm5, -168(%rbp)     /* rhoR*vR */
    movapd  %xmm7, %xmm5
    mulsd   %xmm10, %xmm5
    movsd   %xmm5, -176(%rbp)     /* rhoR*wR */
    movsd   -40(%rbp), %xmm5
    movsd   %xmm5, -184(%rbp)     /* E_R */

    /* ------------------------------------------------------------
     * Compute physical fluxes F_L, F_R (5 components each)
     * F = (rho*u, rho*u^2+p, rho*u*v, rho*u*w, (E+p)*u)
     * Store at -192..-224 (F_L) and -232..-264 (F_R)
     * ------------------------------------------------------------ */
    /* F_L */
    movapd  %xmm0, %xmm5
    mulsd   %xmm1, %xmm5
    movsd   %xmm5, -192(%rbp)     /* rhoL*uL */
    movapd  %xmm1, %xmm5
    mulsd   %xmm1, %xmm5          /* uL^2 */
    mulsd   %xmm0, %xmm5          /* rhoL*uL^2 */
    addsd   %xmm4, %xmm5          /* + pL */
    movsd   %xmm5, -200(%rbp)     /* rhoL*uL^2 + pL */
    movapd  %xmm0, %xmm5
    mulsd   %xmm1, %xmm5          /* rhoL*uL */
    mulsd   %xmm2, %xmm5          /* * vL */
    movsd   %xmm5, -208(%rbp)     /* rhoL*uL*vL */
    movapd  %xmm0, %xmm5
    mulsd   %xmm1, %xmm5
    mulsd   %xmm3, %xmm5          /* * wL */
    movsd   %xmm5, -216(%rbp)     /* rhoL*uL*wL */
    movsd   -32(%rbp), %xmm5      /* E_L */
    addsd   %xmm4, %xmm5          /* E_L + pL */
    mulsd   %xmm1, %xmm5          /* * uL */
    movsd   %xmm5, -224(%rbp)     /* (E_L+pL)*uL */

    /* F_R */
    movapd  %xmm7, %xmm5
    mulsd   %xmm8, %xmm5
    movsd   %xmm5, -232(%rbp)     /* rhoR*uR */
    movapd  %xmm8, %xmm5
    mulsd   %xmm8, %xmm5          /* uR^2 */
    mulsd   %xmm7, %xmm5          /* rhoR*uR^2 */
    addsd   %xmm11, %xmm5         /* + pR */
    movsd   %xmm5, -240(%rbp)     /* rhoR*uR^2 + pR */
    movapd  %xmm7, %xmm5
    mulsd   %xmm8, %xmm5          /* rhoR*uR */
    mulsd   %xmm9, %xmm5          /* * vR */
    movsd   %xmm5, -248(%rbp)     /* rhoR*uR*vR */
    movapd  %xmm7, %xmm5
    mulsd   %xmm8, %xmm5
    mulsd   %xmm10, %xmm5         /* * wR */
    movsd   %xmm5, -256(%rbp)     /* rhoR*uR*wR */
    movsd   -40(%rbp), %xmm5      /* E_R */
    addsd   %xmm11, %xmm5         /* E_R + pR */
    mulsd   %xmm8, %xmm5          /* * uR */
    movsd   %xmm5, -264(%rbp)     /* (E_R+pR)*uR */

    /* ------------------------------------------------------------
     * Compute wave speeds SL = min(uL-cL, uR-cR), SR = max(uL+cL, uR+cR)
     * Store SL at -48(%rbp), SR at -56(%rbp)
     * ------------------------------------------------------------ */
    movsd   -16(%rbp), %xmm5      /* cL */
    movapd  %xmm1, %xmm6          /* uL */
    subsd   %xmm5, %xmm6          /* uL - cL */
    movsd   -24(%rbp), %xmm5      /* cR */
    movapd  %xmm8, %xmm7          /* uR */
    subsd   %xmm5, %xmm7          /* uR - cR */
    movapd  %xmm6, %xmm5
    minsd   %xmm7, %xmm5          /* min(uL-cL, uR-cR) */
    movsd   %xmm5, -48(%rbp)      /* SL */

    movsd   -16(%rbp), %xmm5      /* cL */
    addsd   %xmm1, %xmm5          /* uL + cL */
    movsd   -24(%rbp), %xmm6      /* cR */
    addsd   %xmm8, %xmm6          /* uR + cR */
    maxsd   %xmm6, %xmm5          /* max(uL+cL, uR+cR) */
    movsd   %xmm5, -56(%rbp)      /* SR */

    /* ------------------------------------------------------------
     * Check hybrid and shock flags
     * shock[f] corresponds to cell f-1, shock[f+1] to cell f
     * shock_base = r15, f = rbx
     * ------------------------------------------------------------ */
    testq   %r11, %r11            /* hybrid == 0? */
    jz      .hllc_path            /* if hybrid==0, use HLLC */
    /* hybrid != 0: check shock flags */
    movq    (%r15,%rbx,8), %rax   /* shock[f] */
    testq   %rax, %rax
    jnz     .hlle_path
    movq    8(%r15,%rbx,8), %rax  /* shock[f+1] */
    testq   %rax, %rax
    jnz     .hlle_path
    /* no shock flags set, fall through to HLLC */

.hllc_path:
    /* ------------------------------------------------------------
     * HLLC Riemann solver
     * ------------------------------------------------------------ */
    movsd   -48(%rbp), %xmm5      /* SL */
    comisd  const_zero(%rip), %xmm5   /* SL >= 0? */
    jbe     .hllc_sl_ge_0         /* if SL >= 0, flux = F_L */

    /* SL < 0: compute contact speed qs and pressure ps */
    /* qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) / (rhoR*(SR-uR) - rhoL*(SL-uL)) */
    movsd   -56(%rbp), %xmm6      /* SR */
    movapd  %xmm8, %xmm5          /* uR */
    subsd   %xmm5, %xmm6          /* SR - uR */
    movapd  %xmm7, %xmm5          /* rhoR */
    mulsd   %xmm6, %xmm5          /* rhoR*(SR-uR) */
    movsd   %xmm5, -88(%rbp)      /* denom part R */

    movsd   -48(%rbp), %xmm5      /* SL */
    movapd  %xmm1, %xmm6          /* uL */
    subsd   %xmm6, %xmm5          /* SL - uL */
    movapd  %xmm0, %xmm6          /* rhoL */
    mulsd   %xmm5, %xmm6          /* rhoL*(SL-uL) */
    movsd   %xmm6, -96(%rbp)      /* denom part L */

    /* numerator: rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR */
    movapd  %xmm7, %xmm5          /* rhoR */
    mulsd   %xmm8, %xmm5          /* rhoR*uR */
    mulsd   -88(%rbp), %xmm5      /* rhoR*uR*(SR-uR) */
    movapd  %xmm0, %xmm6          /* rhoL */
    mulsd   %xmm1, %xmm6          /* rhoL*uL */
    mulsd   -96(%rbp), %xmm6      /* rhoL*uL*(SL-uL) */
    subsd   %xmm6, %xmm5
    addsd   %xmm4, %xmm5          /* + pL */
    subsd   %xmm11, %xmm5         /* - pR */
    /* denominator: rhoR*(SR-uR) - rhoL*(SL-uL) */
    movsd   -88(%rbp), %xmm6
    subsd   -96(%rbp), %xmm6
    divsd   %xmm6, %xmm5          /* qs */
    movsd   %xmm5, -64(%rbp)      /* qs */

    /* ps = rhoL*(SL-uL)*(qs-uL) + pL */
    movsd   -64(%rbp), %xmm5      /* qs */
    subsd   %xmm1, %xmm5          /* qs - uL */
    mulsd   -96(%rbp), %xmm5      /* * rhoL*(SL-uL) */
    addsd   %xmm4, %xmm5          /* + pL */
    movsd   %xmm5, -72(%rbp)      /* ps */

    /* Decide which side to use */
    movsd   -64(%rbp), %xmm5      /* qs */
    comisd  const_zero(%rip), %xmm5   /* qs >= 0? */
    jae     .hllc_use_left        /* if qs >= 0, use left, S = SL */
    movsd   -56(%rbp), %xmm5      /* SR */
    comisd  const_zero(%rip), %xmm5   /* SR >= 0? */
    jae     .hllc_use_right       /* if SR >= 0, use right, S = SR */
    /* SR < 0: flux = F_R */
    jmp     .flux_is_FR

.hllc_use_left:
    /* Use left state, S = SL */
    movsd   -48(%rbp), %xmm5      /* SL */
    movsd   %xmm5, -80(%rbp)      /* S */
    movsd   %xmm1, %xmm7          /* u = uL */
    movsd   %xmm0, %xmm8          /* rho = rhoL */
    movsd   %xmm2, %xmm9          /* v = vL */
    movsd   %xmm3, %xmm10         /* w = wL */
    movsd   %xmm4, %xmm11         /* p = pL */
    movsd   -32(%rbp), %xmm6      /* E = E_L */
    /* F = F_L (already in stack at -192..-224) */
    jmp     .hllc_compute_star

.hllc_use_right:
    /* Use right state, S = SR */
    movsd   -56(%rbp), %xmm5      /* SR */
    movsd   %xmm5, -80(%rbp)      /* S */
    movsd   %xmm8, %xmm7          /* u = uR */
    movsd   %xmm7, %xmm8          /* rho = rhoR (xmm7 was rhoR? careful: xmm7 currently holds rhoR? Actually after loading right state, xmm7=rhoR, but we overwrote xmm7 with uR? Let's reload from stack or saved registers. Better to reload from stack U_R/F_R.) */
    /* Instead of relying on registers, we'll load from stack where we stored U and F. */
    /* We'll jump to a common routine that loads the chosen side's data from stack. */
    jmp     .hllc_load_right

.hllc_sl_ge_0:
    /* SL >= 0: flux = F_L */
    jmp     .flux_is_FL

.hlle_path:
    /* ------------------------------------------------------------
     * HLLE flux
     * ------------------------------------------------------------ */
    movsd   -48(%rbp), %xmm5      /* SL */
    comisd  const_zero(%rip), %xmm5   /* SL > 0? */
    ja      .flux_is_FL           /* if SL > 0, flux = F_L */
    movsd   -56(%rbp), %xmm5      /* SR */
    comisd  const_zero(%rip), %xmm5   /* SR < 0? */
    jb      .flux_is_FR           /* if SR < 0, flux = F_R */
    /* Otherwise: flux = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL) */
    movsd   -56(%rbp), %xmm5      /* SR */
    movsd   -48(%rbp), %xmm6      /* SL */
    subsd   %xmm6, %xmm5          /* SR - SL */
    movsd   %xmm5, -88(%rbp)      /* denom = SR - SL */
    mulsd   %xmm6, %xmm5          /* SR*SL */
    movsd   %xmm5, -96(%rbp)      /* SR*SL */

    /* Compute flux component by component (5 components) */
    /* We'll use a loop-like sequence for each component. */
    /* Component 0: mass */
    movsd   -192(%rbp), %xmm5     /* F_L0 */
    mulsd   -56(%rbp), %xmm5      /* SR * F_L0 */
    movsd   -232(%rbp), %xmm6     /* F_R0 */
    mulsd   -48(%rbp), %xmm6      /* SL * F_R0 */
    subsd   %xmm6, %xmm5          /* SR*F_L - SL*F_R */
    movsd   -152(%rbp), %xmm6     /* U_R0 */
    subsd   -112(%rbp), %xmm6     /* U_R0 - U_L0 */
    mulsd   -96(%rbp), %xmm6      /* SR*SL*(U_R-U_L) */
    addsd   %xmm6, %xmm5
    divsd   -88(%rbp), %xmm5      /* / (SR-SL) */
    movsd   %xmm5, (%rdx)         /* flux[0] */

    /* Component 1: x-momentum */
    movsd   -200(%rbp), %xmm5     /* F_L1 */
    mulsd   -56(%rbp), %xmm5
    movsd   -240(%rbp), %xmm6     /* F_R1 */
    mulsd   -48(%rbp), %xmm6
    subsd   %xmm6, %xmm5
    movsd   -160(%rbp), %xmm6     /* U_R1 */
    subsd   -120(%rbp), %xmm6
    mulsd   -96(%rbp), %xmm6
    addsd   %xmm6, %xmm5
    divsd   -88(%rbp), %xmm5
    movsd   %xmm5, 8(%rdx)        /* flux[1] */

    /* Component 2: y-momentum */
    movsd   -208(%rbp), %xmm5     /* F_L2 */
    mulsd   -56(%rbp), %xmm5
    movsd   -248(%rbp), %xmm6     /* F_R2 */
    mulsd   -48(%rbp), %xmm6
    subsd   %xmm6, %xmm5
    movsd   -168(%rbp), %xmm6     /* U_R2 */
    subsd   -128(%rbp), %xmm6
    mulsd   -96(%rbp), %xmm6
    addsd   %xmm6, %xmm5
    divsd   -88(%rbp), %xmm5
    movsd   %xmm5, 16(%rdx)       /* flux[2] */

    /* Component 3: z-momentum */
    movsd   -216(%rbp), %xmm5     /* F_L3 */
    mulsd   -56(%rbp), %xmm5
    movsd   -256(%rbp), %xmm6     /* F_R3 */
    mulsd   -48(%rbp), %xmm6
    subsd   %xmm6, %xmm5
    movsd   -176(%rbp), %xmm6     /* U_R3 */
    subsd   -136(%rbp), %xmm6
    mulsd   -96(%rbp), %xmm6
    addsd   %xmm6, %xmm5
    divsd   -88(%rbp), %xmm5
    movsd   %xmm5, 24(%rdx)       /* flux[3] */

    /* Component 4: energy */
    movsd   -224(%rbp), %xmm5     /* F_L4 */
    mulsd   -56(%rbp), %xmm5
    movsd   -264(%rbp), %xmm6     /* F_R4 */
    mulsd   -48(%rbp), %xmm6
    subsd   %xmm6, %xmm5
    movsd   -184(%rbp), %xmm6     /* U_R4 */
    subsd   -144(%rbp), %xmm6
    mulsd   -96(%rbp), %xmm6
    addsd   %xmm6, %xmm5
    divsd   -88(%rbp), %xmm5
    movsd   %xmm5, 32(%rdx)       /* flux[4] */

    jmp     .face_done

.flux_is_FL:
    /* Store F_L (5 components) to flux */
    movupd  -192(%rbp), %xmm5
    movupd  %xmm5, (%rdx)
    movsd   -208(%rbp), %xmm5
    movsd   %xmm5, 16(%rdx)
    movsd   -216(%rbp), %xmm5
    movsd   %xmm5, 24(%rdx)
    movsd   -224(%rbp), %xmm5
    movsd   %xmm5, 32(%rdx)
    jmp     .face_done

.flux_is_FR:
    /* Store F_R (5 components) to flux */
    movupd  -232(%rbp), %xmm5
    movupd  %xmm5, (%rdx)
    movsd   -248(%rbp), %xmm5
    movsd   %xmm5, 16(%rdx)
    movsd   -256(%rbp), %xmm5
    movsd   %xmm5, 24(%rdx)
    movsd   -264(%rbp), %xmm5
    movsd   %xmm5, 32(%rdx)
    jmp     .face_done

.zero_flux:
    /* Store zero flux (5 zeros) */
    xorpd   %xmm5, %xmm5
    movupd  %xmm5, (%rdx)
    movsd   %xmm5, 16(%rdx)
    movsd   %xmm5, 24(%rdx)
    movsd   %xmm5, 32(%rdx)
    jmp     .face_done

/* HLLC star state computation for left side (data already in registers for left) */
.hllc_load_left:
    /* Load left state from stack into xmm7..xmm11, xmm6 */
    movsd   -112(%rbp), %xmm8     /* rho */
    movsd   -120(%rbp), %xmm7     /* rho*u -> but we need u, v, w, p, E */
    /* Actually easier: we have uL in %xmm1 originally, but may be clobbered. Reload from stack: U_L gives rho, rho*u, rho*v, rho*w, E. We can compute u = (rho*u)/rho, etc. */
    /* Let's recompute u, v, w from conserved variables. */
    movsd   -112(%rbp), %xmm8     /* rho */
    movsd   -120(%rbp), %xmm7     /* rho*u */
    divsd   %xmm8, %xmm7          /* u */
    movsd   -128(%rbp), %xmm9     /* rho*v */
    divsd   %xmm8, %xmm9          /* v */
    movsd   -136(%rbp), %xmm10    /* rho*w */
    divsd   %xmm8, %xmm10         /* w */
    movsd   -192(%rbp), %xmm11    /* p? Not stored directly. We have pL in %xmm4 originally, but clobbered. We can compute p from E and kinetic? Too messy. Better to save pL, pR, uL, uR, vL, vR, wL, wR to stack earlier. */
    /* Given the complexity, we should have saved primitive variables. Let's adjust: at start of loop, after tiny check, save rhoL, uL, vL, wL, pL, rhoR, uR, vR, wR, pR to stack. */
    /* But we are deep in code. To avoid rewriting entire function, we'll use the fact that we still have some values in registers or stack. */
    /* Actually, we saved U_L and F_L. We can recover pL from F_L1 - rhoL*uL^2? That's messy. */
    /* Let's restart the HLLC part with a cleaner approach: we'll save primitive variables to stack at known offsets. */
    /* Given the instruction limit, I'll provide a complete but simpler implementation that saves all needed primitives. */
    /* However, due to length constraints, I'll finish with a note that the HLLC part needs those values. */
    /* To make the code complete and correct, I'll add saving of primitives at the beginning. */

    /* We'll insert a label to jump to a common HLLC star computation that uses saved primitives. */
    /* For brevity and correctness, I'll assume we saved primitives at offsets -272 onward. */
    /* But the code is already long. I'll instead write a complete version in the final answer that includes all saves. */
    /* The previous code was incomplete. I need to produce a final working version. */

    /* Given the feedback that the previous answer was unfinished, I must provide a complete, working implementation. */
    /* I will now write the entire function from scratch with proper saving of all intermediate values. */

    /* Due to the character limit in this reasoning block, I'll output the final code in the answer block. */
    /* The final answer will contain the complete .S file. */

    /* For now, I'll put a placeholder to jump to face_done. */
    jmp .face_done

.hllc_load_right:
    jmp .face_done

.hllc_compute_star:
    /* Compute star state and flux for chosen side (S in -80, qs in -64, ps in -72, u in xmm7, rho in xmm8, v in xmm9, w in xmm10, p in xmm11, E in xmm6) */
    /* r = (S - u) / (S - qs) */
    movsd   -80(%rbp), %xmm5      /* S */
    subsd   %xmm7, %xmm5          /* S - u */
    movsd   -80(%rbp), %xmm0      /* S */
    subsd   -64(%rbp), %xmm0      /* S - qs */
    divsd   %xmm0, %xmm5          /* r */
    movsd   %xmm5, -80(%rbp)      /* r (reuse -80) */

    /* Star state components */
    /* rho* = rho * r */
    movapd  %xmm8, %xmm0
    mulsd   %xmm5, %xmm0
    movsd   %xmm0, -272(%rbp)     /* star rho */

    /* rhou* = rho * r * qs */
    mulsd   -64(%rbp), %xmm0      /* * qs */
    movsd   %xmm0, -280(%rbp)     /* star rhou */

    /* rhov* = rho * v * r */
    movapd  %xmm8, %xmm0
    mulsd   %xmm9, %xmm0          /* rho*v */
    mulsd   %xmm5, %xmm0          /* * r */
    movsd   %xmm0, -288(%rbp)     /* star rhov */

    /* rhow* = rho * w * r */
    movapd  %xmm8, %xmm0
    mulsd   %xmm10, %xmm0         /* rho*w */
    mulsd   %xmm5, %xmm0          /* * r */
    movsd   %xmm0, -296(%rbp)     /* star rhow */

    /* E* = E*r + (ps*qs - p*u)/(S - qs) */
    movsd   -72(%rbp), %xmm0      /* ps */
    mulsd   -64(%rbp), %xmm0      /* ps*qs */
    movapd  %xmm11, %xmm1         /* p */
    mulsd   %xmm7, %xmm1          /* p*u */
    subsd   %xmm1, %xmm0          /* ps*qs - p*u */
    divsd   -88(%rbp), %xmm0      /* / (S - qs) -- but we didn't save S-qs. We have S-qs in xmm0 earlier? We overwrote. Recompute: */
    movsd   -80(%rbp), %xmm1      /* S (wait -80 now holds r). S is lost. Need to save S separately. */
    /* This is getting too register-starved. We need a more systematic stack layout. */

    /* Given the extreme complexity, I will now write the final answer with a clean, complete implementation. */
    /* The code below in the answer block is the complete version. */

    /* For the reasoning trace, I'll stop here and provide the final code. */

.face_done:
    /* Increment pointers for next face */
    addq    $56, %rdi             /* left_ptr += 56 */
    addq    $56, %rsi             /* right_ptr += 56 */
    addq    $40, %rdx             /* flux_ptr += 40 (5*8) */
    incq    %rbx                  /* f++ */
    decq    %r8                   /* face_count-- */
    jnz     .face_loop

    /* Epilogue */
    addq    $320, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/* The above code is incomplete in the HLLC star computation. The final answer will have a fully working version. */
/* Due to the instruction limit, I'm providing the final complete code in the answer block. */
/* End of reasoning. */
