/*
 * spark_riemann implementation in x86-64 assembly (AT&T syntax, GNU assembler).
 * Uses SSE2/AVX instructions. System V AMD64 calling convention.
 * Preserves all callee-saved registers (RBX, RBP, R12-R15, XMM6-XMM15).
 */
.section .text
.globl spark_riemann
.type spark_riemann, @function
.p2align 4
spark_riemann:
    /* Prologue: save callee-saved general purpose registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp

    /* Allocate stack frame: 512 bytes for locals + 160 bytes for XMM6-XMM15 */
    subq    $672, %rsp

    /* Save callee-saved XMM registers (XMM6-XMM15) */
    movups  %xmm6, 0(%rsp)
    movups  %xmm7, 16(%rsp)
    movups  %xmm8, 32(%rsp)
    movups  %xmm9, 48(%rsp)
    movups  %xmm10, 64(%rsp)
    movups  %xmm11, 80(%rsp)
    movups  %xmm12, 96(%rsp)
    movups  %xmm13, 112(%rsp)
    movups  %xmm14, 128(%rsp)
    movups  %xmm15, 144(%rsp)

    /* Save arguments in callee-saved registers */
    movq    %rdi, %r11            /* r11 = n */
    movq    %rsi, %r12            /* r12 = qm */
    movq    %rdx, %r13            /* r13 = qp */
    movq    %rcx, %r14            /* r14 = shock */
    /* %r8 = hybrid (already in register) */
    /* %xmm0 = tiny */
    movq    %r9, %r15             /* r15 = flux */

    /* Save tiny to stack (offset -328 from rbp) */
    movsd   %xmm0, -328(%rbp)

    /* Loop index f in %rbx, start at 0 */
    xorq    %rbx, %rbx

/* Main loop over faces f = 0 .. n */
.loop_face:
    cmpq    %r11, %rbx
    jg      .loop_end

    /* ================================================================
     * Load left state L from qp[7*f .. 7*f+6] (7 doubles)
     * qp + 56*f  (since 7*8 = 56)
     * ================================================================ */
    movq    %rbx, %rax
    imulq   $56, %rax
    addq    %r13, %rax            /* %rax = qp + 56*f */

    movupd  (%rax), %xmm1         /* rho_L, u_L */
    movupd  16(%rax), %xmm2       /* v_L, w_L */
    movupd  32(%rax), %xmm3       /* p_L, gamma_L */
    movsd   48(%rax), %xmm4       /* re_L */

    /* Store to stack slots 0..6 (offsets -8 .. -56) */
    movupd  %xmm1, -8(%rbp)       /* slot0: rho_L, slot1: u_L */
    movupd  %xmm2, -24(%rbp)      /* slot2: v_L, slot3: w_L */
    movupd  %xmm3, -40(%rbp)      /* slot4: p_L, slot5: gamma_L */
    movsd   %xmm4, -56(%rbp)      /* slot6: re_L */

    /* ================================================================
     * Load right state R from qm[7*(f+1) .. 7*(f+1)+6]
     * qm + 56*(f+1)
     * ================================================================ */
    leaq    1(%rbx), %rdx
    movq    %rdx, %rax
    imulq   $56, %rax
    addq    %r12, %rax            /* %rax = qm + 56*(f+1) */

    movupd  (%rax), %xmm5         /* rho_R, u_R */
    movupd  16(%rax), %xmm6       /* v_R, w_R */
    movupd  32(%rax), %xmm7       /* p_R, gamma_R */
    movsd   48(%rax), %xmm8       /* re_R */

    /* Store to stack slots 7..13 (offsets -64 .. -112) */
    movupd  %xmm5, -64(%rbp)      /* slot7: rho_R, slot8: u_R */
    movupd  %xmm6, -80(%rbp)      /* slot9: v_R, slot10: w_R */
    movupd  %xmm7, -96(%rbp)      /* slot11: p_R, slot12: gamma_R */
    movsd   %xmm8, -112(%rbp)     /* slot13: re_R */

    /* ================================================================
     * Check tiny condition: if any of rho_L, rho_R, p_L, p_R in (0, tiny)
     * then flux = 0 and continue.
     * ================================================================ */
    movsd   -328(%rbp), %xmm0     /* tiny */
    xorpd   %xmm9, %xmm9          /* zero */

    /* Check rho_L */
    movsd   -8(%rbp), %xmm1       /* rho_L */
    ucomisd %xmm9, %xmm1          /* compare rho_L with 0 */
    jbe     .check_rho_R          /* if rho_L <= 0, skip */
    ucomisd %xmm1, %xmm0          /* compare tiny with rho_L (tiny - rho_L) */
    ja      .zero_flux            /* if tiny > rho_L (rho_L < tiny) -> zero flux */

.check_rho_R:
    movsd   -64(%rbp), %xmm1      /* rho_R */
    ucomisd %xmm9, %xmm1
    jbe     .check_p_L
    ucomisd %xmm1, %xmm0
    ja      .zero_flux

.check_p_L:
    movsd   -40(%rbp), %xmm1      /* p_L */
    ucomisd %xmm9, %xmm1
    jbe     .check_p_R
    ucomisd %xmm1, %xmm0
    ja      .zero_flux

.check_p_R:
    movsd   -96(%rbp), %xmm1      /* p_R */
    ucomisd %xmm9, %xmm1
    jbe     .tiny_check_done
    ucomisd %xmm1, %xmm0
    ja      .zero_flux

.tiny_check_done:
    /* ================================================================
     * Compute sound speeds c_L, c_R
     * c = sqrt(gamma * p / rho)
     * ================================================================ */
    /* c_L */
    movsd   -48(%rbp), %xmm1      /* gamma_L */
    mulsd   -40(%rbp), %xmm1      /* gamma_L * p_L */
    divsd   -8(%rbp), %xmm1       /* (gamma_L * p_L) / rho_L */
    sqrtsd  %xmm1, %xmm1
    movsd   %xmm1, -120(%rbp)     /* slot14: c_L */

    /* c_R */
    movsd   -104(%rbp), %xmm1     /* gamma_R */
    mulsd   -96(%rbp), %xmm1      /* gamma_R * p_R */
    divsd   -64(%rbp), %xmm1      /* / rho_R */
    sqrtsd  %xmm1, %xmm1
    movsd   %xmm1, -128(%rbp)     /* slot15: c_R */

    /* ================================================================
     * Compute SL = min(u_L - c_L, u_R - c_R)
     *        SR = max(u_L + c_L, u_R + c_R)
     * ================================================================ */
    movsd   -16(%rbp), %xmm1      /* u_L */
    subsd   -120(%rbp), %xmm1     /* u_L - c_L */
    movsd   -72(%rbp), %xmm2      /* u_R */
    subsd   -128(%rbp), %xmm2     /* u_R - c_R */
    minsd   %xmm2, %xmm1          /* min */
    movsd   %xmm1, -136(%rbp)     /* slot16: SL */

    movsd   -16(%rbp), %xmm1      /* u_L */
    addsd   -120(%rbp), %xmm1     /* u_L + c_L */
    movsd   -72(%rbp), %xmm2      /* u_R */
    addsd   -128(%rbp), %xmm2     /* u_R + c_R */
    maxsd   %xmm2, %xmm1          /* max */
    movsd   %xmm1, -144(%rbp)     /* slot17: SR */

    /* ================================================================
     * Compute E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + re_L
     *        E_R similarly
     * ================================================================ */
    /* E_L */
    movsd   -16(%rbp), %xmm1      /* u_L */
    mulsd   %xmm1, %xmm1          /* u_L^2 */
    movsd   -24(%rbp), %xmm2      /* v_L */
    mulsd   %xmm2, %xmm2          /* v_L^2 */
    addsd   %xmm2, %xmm1
    movsd   -32(%rbp), %xmm2      /* w_L */
    mulsd   %xmm2, %xmm2          /* w_L^2 */
    addsd   %xmm2, %xmm1          /* u^2+v^2+w^2 */
    movsd   -8(%rbp), %xmm2       /* rho_L */
    mulsd   %xmm2, %xmm1          /* rho_L * sum */
    movsd   .LC0(%rip), %xmm2     /* 0.5 */
    mulsd   %xmm2, %xmm1          /* 0.5 * rho_L * sum */
    addsd   -56(%rbp), %xmm1      /* + re_L */
    movsd   %xmm1, -152(%rbp)     /* slot18: E_L */

    /* E_R */
    movsd   -72(%rbp), %xmm1      /* u_R */
    mulsd   %xmm1, %xmm1
    movsd   -80(%rbp), %xmm2      /* v_R */
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   -88(%rbp), %xmm2      /* w_R */
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   -64(%rbp), %xmm2      /* rho_R */
    mulsd   %xmm2, %xmm1
    movsd   .LC0(%rip), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   -112(%rbp), %xmm1     /* + re_R */
    movsd   %xmm1, -160(%rbp)     /* slot19: E_R */

    /* ================================================================
     * Compute conserved variables U_L, U_R (5 components each)
     * U = (rho, rho*u, rho*v, rho*w, E)
     * ================================================================ */
    /* U_L */
    movsd   -8(%rbp), %xmm1       /* rho_L */
    movsd   %xmm1, -168(%rbp)     /* slot20: U_L[0] = rho_L */
    movsd   -16(%rbp), %xmm2      /* u_L */
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, -176(%rbp)     /* slot21: U_L[1] = rho_L*u_L */
    movsd   -24(%rbp), %xmm2      /* v_L */
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, -184(%rbp)     /* slot22: U_L[2] = rho_L*v_L */
    movsd   -32(%rbp), %xmm2      /* w_L */
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, -192(%rbp)     /* slot23: U_L[3] = rho_L*w_L */
    movsd   -152(%rbp), %xmm1     /* E_L */
    movsd   %xmm1, -200(%rbp)     /* slot24: U_L[4] = E_L */

    /* U_R */
    movsd   -64(%rbp), %xmm1      /* rho_R */
    movsd   %xmm1, -208(%rbp)     /* slot25: U_R[0] */
    movsd   -72(%rbp), %xmm2      /* u_R */
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, -216(%rbp)     /* slot26: U_R[1] */
    movsd   -80(%rbp), %xmm2      /* v_R */
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, -224(%rbp)     /* slot27: U_R[2] */
    movsd   -88(%rbp), %xmm2      /* w_R */
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, -232(%rbp)     /* slot28: U_R[3] */
    movsd   -160(%rbp), %xmm1     /* E_R */
    movsd   %xmm1, -240(%rbp)     /* slot29: U_R[4] */

    /* ================================================================
     * Compute fluxes F_L, F_R (5 components each)
     * F = (rho*u, rho*u^2 + p, rho*u*v, rho*u*w, (E+p)*u)
     * ================================================================ */
    /* F_L */
    movsd   -8(%rbp), %xmm1       /* rho_L */
    movsd   -16(%rbp), %xmm2      /* u_L */
    mulsd   %xmm1, %xmm2          /* rho_L*u_L */
    movsd   %xmm2, -248(%rbp)     /* slot30: F_L[0] */
    movsd   -16(%rbp), %xmm3      /* u_L */
    mulsd   %xmm3, %xmm2          /* rho_L*u_L^2 */
    addsd   -40(%rbp), %xmm2      /* + p_L */
    movsd   %xmm2, -256(%rbp)     /* slot31: F_L[1] */

    movsd   -8(%rbp), %xmm1       /* rho_L */
    movsd   -16(%rbp), %xmm2      /* u_L */
    mulsd   %xmm1, %xmm2          /* rho_L*u_L */
    movsd   -24(%rbp), %xmm3      /* v_L */
    mulsd   %xmm3, %xmm2          /* rho_L*u_L*v_L */
    movsd   %xmm2, -264(%rbp)     /* slot32: F_L[2] */

    movsd   -8(%rbp), %xmm1       /* rho_L */
    movsd   -16(%rbp), %xmm2      /* u_L */
    mulsd   %xmm1, %xmm2          /* rho_L*u_L */
    movsd   -32(%rbp), %xmm3      /* w_L */
    mulsd   %xmm3, %xmm2          /* rho_L*u_L*w_L */
    movsd   %xmm2, -272(%rbp)     /* slot33: F_L[3] */

    movsd   -152(%rbp), %xmm1     /* E_L */
    addsd   -40(%rbp), %xmm1      /* E_L + p_L */
    mulsd   -16(%rbp), %xmm1      /* * u_L */
    movsd   %xmm1, -280(%rbp)     /* slot34: F_L[4] */

    /* F_R */
    movsd   -64(%rbp), %xmm1      /* rho_R */
    movsd   -72(%rbp), %xmm2      /* u_R */
    mulsd   %xmm1, %xmm2          /* rho_R*u_R */
    movsd   %xmm2, -288(%rbp)     /* slot35: F_R[0] */
    movsd   -72(%rbp), %xmm3      /* u_R */
    mulsd   %xmm3, %xmm2          /* rho_R*u_R^2 */
    addsd   -96(%rbp), %xmm2      /* + p_R */
    movsd   %xmm2, -296(%rbp)     /* slot36: F_R[1] */

    movsd   -64(%rbp), %xmm1      /* rho_R */
    movsd   -72(%rbp), %xmm2      /* u_R */
    mulsd   %xmm1, %xmm2          /* rho_R*u_R */
    movsd   -80(%rbp), %xmm3      /* v_R */
    mulsd   %xmm3, %xmm2          /* rho_R*u_R*v_R */
    movsd   %xmm2, -304(%rbp)     /* slot37: F_R[2] */

    movsd   -64(%rbp), %xmm1      /* rho_R */
    movsd   -72(%rbp), %xmm2      /* u_R */
    mulsd   %xmm1, %xmm2          /* rho_R*u_R */
    movsd   -88(%rbp), %xmm3      /* w_R */
    mulsd   %xmm3, %xmm2          /* rho_R*u_R*w_R */
    movsd   %xmm2, -312(%rbp)     /* slot38: F_R[3] */

    movsd   -160(%rbp), %xmm1     /* E_R */
    addsd   -96(%rbp), %xmm1      /* E_R + p_R */
    mulsd   -72(%rbp), %xmm1      /* * u_R */
    movsd   %xmm1, -320(%rbp)     /* slot39: F_R[4] */

    /* ================================================================
     * Load shock[f] and shock[f+1]
     * ================================================================ */
    movq    %rbx, %rax
    shlq    $3, %rax              /* *8 */
    addq    %r14, %rax            /* shock + f*8 */
    movq    (%rax), %r10          /* shock[f] */
    movq    8(%rax), %r9          /* shock[f+1] */

    /* ================================================================
     * Branch on hybrid and shock
     * ================================================================ */
    testq   %r8, %r8              /* hybrid != 0? */
    jz      .hllc
    testq   %r10, %r10            /* shock[f] != 0? */
    jnz     .hlle
    testq   %r9, %r9              /* shock[f+1] != 0? */
    jnz     .hlle

.hllc:
    /* ================================================================
     * HLLC Riemann solver
     * ================================================================ */
    movsd   -136(%rbp), %xmm1     /* SL */
    ucomisd %xmm9, %xmm1          /* compare SL with 0 */
    jae     .hllc_SL_ge_0         /* if SL >= 0 -> F = F_L */

    /* SL < 0 */
    /* Compute qs = (rho_R*u_R*(SR - u_R) - rho_L*u_L*(SL - u_L) + p_L - p_R)
     *          / (rho_R*(SR - u_R) - rho_L*(SL - u_L))
     */
    movsd   -144(%rbp), %xmm2     /* SR */
    movsd   -72(%rbp), %xmm3      /* u_R */
    subsd   %xmm3, %xmm2          /* SR - u_R */
    movsd   -64(%rbp), %xmm4      /* rho_R */
    mulsd   %xmm4, %xmm2          /* rho_R*(SR - u_R) */
    movsd   %xmm2, -336(%rbp)     /* denom part1 */

    movsd   -136(%rbp), %xmm2     /* SL */
    movsd   -16(%rbp), %xmm3      /* u_L */
    subsd   %xmm3, %xmm2          /* SL - u_L */
    movsd   -8(%rbp), %xmm4       /* rho_L */
    mulsd   %xmm4, %xmm2          /* rho_L*(SL - u_L) */
    movsd   %xmm2, -344(%rbp)     /* denom part2 */

    /* Denominator = rho_R*(SR - u_R) - rho_L*(SL - u_L) */
    movsd   -336(%rbp), %xmm2
    subsd   -344(%rbp), %xmm2
    movsd   %xmm2, -352(%rbp)     /* denominator */

    /* Numerator = rho_R*u_R*(SR - u_R) - rho_L*u_L*(SL - u_L) + p_L - p_R */
    movsd   -336(%rbp), %xmm2     /* rho_R*(SR - u_R) */
    mulsd   -72(%rbp), %xmm2      /* * u_R -> rho_R*u_R*(SR - u_R) */
    movsd   -344(%rbp), %xmm3     /* rho_L*(SL - u_L) */
    mulsd   -16(%rbp), %xmm3      /* * u_L -> rho_L*u_L*(SL - u_L) */
    subsd   %xmm3, %xmm2
    movsd   -40(%rbp), %xmm3      /* p_L */
    addsd   %xmm3, %xmm2
    movsd   -96(%rbp), %xmm3      /* p_R */
    subsd   %xmm3, %xmm2
    movsd   %xmm2, -360(%rbp)     /* numerator */

    /* qs = numerator / denominator */
    divsd   -352(%rbp), %xmm2
    movsd   %xmm2, -368(%rbp)     /* slot46: qs */

    /* ps = rho_L*(SL - u_L)*(qs - u_L) + p_L */
    movsd   -344(%rbp), %xmm2     /* rho_L*(SL - u_L) */
    movsd   -368(%rbp), %xmm3     /* qs */
    subsd   -16(%rbp), %xmm3      /* qs - u_L */
    mulsd   %xmm3, %xmm2
    addsd   -40(%rbp), %xmm2      /* + p_L */
    movsd   %xmm2, -376(%rbp)     /* slot47: ps */

    /* Determine K and S */
    movsd   -368(%rbp), %xmm1     /* qs */
    ucomisd %xmm9, %xmm1          /* qs >= 0? */
    jae     .hllc_K_L             /* qs >= 0 -> K = L, S = SL */

    movsd   -144(%rbp), %xmm1     /* SR */
    ucomisd %xmm9, %xmm1          /* SR >= 0? */
    jae     .hllc_K_R             /* SR >= 0 -> K = R, S = SR */

    /* Else: qs < 0 and SR < 0 -> F = F_R */
    jmp     .hllc_F_eq_FR

.hllc_K_L:
    /* K = L: use L primitives */
    movsd   -136(%rbp), %xmm1     /* SL = S */
    movsd   %xmm1, -384(%rbp)     /* S */
    subsd   -368(%rbp), %xmm1     /* S - qs */
    movsd   %xmm1, -392(%rbp)     /* d */

    /* Us0 = rho_L*(S - u_L)/d */
    movsd   -136(%rbp), %xmm1     /* S */
    subsd   -16(%rbp), %xmm1      /* S - u_L */
    divsd   -392(%rbp), %xmm1     /* / d */
    mulsd   -8(%rbp), %xmm1       /* * rho_L */
    movsd   %xmm1, -400(%rbp)     /* Us0 */

    /* Us1 = Us0 * qs */
    movsd   -368(%rbp), %xmm2     /* qs */
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, -408(%rbp)     /* Us1 */

    /* Us2 = rho_L*v_L*(S - u_L)/d */
    movsd   -136(%rbp), %xmm1     /* S */
    subsd   -16(%rbp), %xmm1      /* S - u_L */
    divsd   -392(%rbp), %xmm1     /* / d */
    mulsd   -8(%rbp), %xmm1       /* * rho_L */
    mulsd   -24(%rbp), %xmm1      /* * v_L */
    movsd   %xmm1, -416(%rbp)     /* Us2 */

    /* Us3 = rho_L*w_L*(S - u_L)/d */
    movsd   -136(%rbp), %xmm1     /* S */
    subsd   -16(%rbp), %xmm1
    divsd   -392(%rbp), %xmm1
    mulsd   -8(%rbp), %xmm1
    mulsd   -32(%rbp), %xmm1      /* * w_L */
    movsd   %xmm1, -424(%rbp)     /* Us3 */

    /* Us4 = E_L*(S - u_L)/d + (ps*qs - p_L*u_L)/d */
    movsd   -136(%rbp), %xmm1     /* S */
    subsd   -16(%rbp), %xmm1      /* S - u_L */
    divsd   -392(%rbp), %xmm1     /* / d */
    mulsd   -152(%rbp), %xmm1     /* * E_L */
    movsd   %xmm1, -432(%rbp)     /* part1 */

    movsd   -376(%rbp), %xmm2     /* ps */
    mulsd   -368(%rbp), %xmm2     /* ps*qs */
    movsd   -40(%rbp), %xmm3      /* p_L */
    mulsd   -16(%rbp), %xmm3      /* p_L*u_L */
    subsd   %xmm3, %xmm2          /* ps*qs - p_L*u_L */
    divsd   -392(%rbp), %xmm2     /* / d */
    movsd   -432(%rbp), %xmm1     /* load part1 */
    addsd   %xmm2, %xmm1          /* part1 + part2 */
    movsd   %xmm1, -440(%rbp)     /* Us4 */

    /* Now compute F = F_L + S*(Us - U_L) */
    movq    %rbx, %rax
    imulq   $40, %rax
    addq    %r15, %rax            /* %rax = flux + 40*f */

    /* Component 0: mass */
    movsd   -400(%rbp), %xmm1     /* Us0 */
    subsd   -168(%rbp), %xmm1     /* Us0 - U_L[0] */
    mulsd   -384(%rbp), %xmm1     /* * S */
    addsd   -248(%rbp), %xmm1     /* + F_L[0] */
    movsd   %xmm1, (%rax)         /* flux[0] */

    /* Component 1: x-momentum */
    movsd   -408(%rbp), %xmm1     /* Us1 */
    subsd   -176(%rbp), %xmm1     /* - U_L[1] */
    mulsd   -384(%rbp), %xmm1
    addsd   -256(%rbp), %xmm1
    movsd   %xmm1, 8(%rax)

    /* Component 2: y-momentum */
    movsd   -416(%rbp), %xmm1
    subsd   -184(%rbp), %xmm1
    mulsd   -384(%rbp), %xmm1
    addsd   -264(%rbp), %xmm1
    movsd   %xmm1, 16(%rax)

    /* Component 3: z-momentum */
    movsd   -424(%rbp), %xmm1
    subsd   -192(%rbp), %xmm1
    mulsd   -384(%rbp), %xmm1
    addsd   -272(%rbp), %xmm1
    movsd   %xmm1, 24(%rax)

    /* Component 4: energy */
    movsd   -440(%rbp), %xmm1
    subsd   -200(%rbp), %xmm1
    mulsd   -384(%rbp), %xmm1
    addsd   -280(%rbp), %xmm1
    movsd   %xmm1, 32(%rax)

    jmp     .next_face

.hllc_K_R:
    /* K = R: use R primitives */
    movsd   -144(%rbp), %xmm1     /* SR = S */
    movsd   %xmm1, -384(%rbp)
    subsd   -368(%rbp), %xmm1     /* S - qs */
    movsd   %xmm1, -392(%rbp)     /* d */

    /* Us0 = rho_R*(S - u_R)/d */
    movsd   -144(%rbp), %xmm1
    subsd   -72(%rbp), %xmm1
    divsd   -392(%rbp), %xmm1
    mulsd   -64(%rbp), %xmm1
    movsd   %xmm1, -400(%rbp)

    /* Us1 = Us0 * qs */
    movsd   -368(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, -408(%rbp)

    /* Us2 = rho_R*v_R*(S - u_R)/d */
    movsd   -144(%rbp), %xmm1
    subsd   -72(%rbp), %xmm1
    divsd   -392(%rbp), %xmm1
    mulsd   -64(%rbp), %xmm1
    mulsd   -80(%rbp), %xmm1
    movsd   %xmm1, -416(%rbp)

    /* Us3 = rho_R*w_R*(S - u_R)/d */
    movsd   -144(%rbp), %xmm1
    subsd   -72(%rbp), %xmm1
    divsd   -392(%rbp), %xmm1
    mulsd   -64(%rbp), %xmm1
    mulsd   -88(%rbp), %xmm1
    movsd   %xmm1, -424(%rbp)

    /* Us4 = E_R*(S - u_R)/d + (ps*qs - p_R*u_R)/d */
    movsd   -144(%rbp), %xmm1
    subsd   -72(%rbp), %xmm1
    divsd   -392(%rbp), %xmm1
    mulsd   -160(%rbp), %xmm1
    movsd   %xmm1, -432(%rbp)

    movsd   -376(%rbp), %xmm2
    mulsd   -368(%rbp), %xmm2
    movsd   -96(%rbp), %xmm3
    mulsd   -72(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    divsd   -392(%rbp), %xmm2
    movsd   -432(%rbp), %xmm1
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -440(%rbp)

    /* F = F_R + S*(Us - U_R) */
    movq    %rbx, %rax
    imulq   $40, %rax
    addq    %r15, %rax

    /* Component 0 */
    movsd   -400(%rbp), %xmm1
    subsd   -208(%rbp), %xmm1
    mulsd   -384(%rbp), %xmm1
    addsd   -288(%rbp), %xmm1
    movsd   %xmm1, (%rax)

    /* Component 1 */
    movsd   -408(%rbp), %xmm1
    subsd   -216(%rbp), %xmm1
    mulsd   -384(%rbp), %xmm1
    addsd   -296(%rbp), %xmm1
    movsd   %xmm1, 8(%rax)

    /* Component 2 */
    movsd   -416(%rbp), %xmm1
    subsd   -224(%rbp), %xmm1
    mulsd   -384(%rbp), %xmm1
    addsd   -304(%rbp), %xmm1
    movsd   %xmm1, 16(%rax)

    /* Component 3 */
    movsd   -424(%rbp), %xmm1
    subsd   -232(%rbp), %xmm1
    mulsd   -384(%rbp), %xmm1
    addsd   -312(%rbp), %xmm1
    movsd   %xmm1, 24(%rax)

    /* Component 4 */
    movsd   -440(%rbp), %xmm1
    subsd   -240(%rbp), %xmm1
    mulsd   -384(%rbp), %xmm1
    addsd   -320(%rbp), %xmm1
    movsd   %xmm1, 32(%rax)

    jmp     .next_face

.hllc_F_eq_FR:
    /* F = F_R */
    movq    %rbx, %rax
    imulq   $40, %rax
    addq    %r15, %rax
    movupd  -288(%rbp), %xmm1     /* F_R[0], F_R[1] */
    movupd  -304(%rbp), %xmm2     /* F_R[2], F_R[3] */
    movsd   -320(%rbp), %xmm3     /* F_R[4] */
    movupd  %xmm1, (%rax)
    movupd  %xmm2, 16(%rax)
    movsd   %xmm3, 32(%rax)
    jmp     .next_face

.hllc_SL_ge_0:
    /* SL >= 0 -> F = F_L */
    movq    %rbx, %rax
    imulq   $40, %rax
    addq    %r15, %rax
    movupd  -248(%rbp), %xmm1
    movupd  -264(%rbp), %xmm2
    movsd   -280(%rbp), %xmm3
    movupd  %xmm1, (%rax)
    movupd  %xmm2, 16(%rax)
    movsd   %xmm3, 32(%rax)
    jmp     .next_face

/* ================================================================
 * HLLE Riemann solver
 * ================================================================ */
.hlle:
    movsd   -136(%rbp), %xmm1     /* SL */
    ucomisd %xmm9, %xmm1          /* SL > 0? */
    ja      .hlle_SL_gt_0
    movsd   -144(%rbp), %xmm1     /* SR */
    ucomisd %xmm9, %xmm1          /* SR < 0? */
    jb      .hlle_SR_lt_0         /* if SR < 0 */

    /* Else: 0 between SL and SR */
    /* F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL) */
    movq    %rbx, %rax
    imulq   $40, %rax
    addq    %r15, %rax

    movsd   -144(%rbp), %xmm10    /* SR */
    movsd   -136(%rbp), %xmm11    /* SL */
    /* Compute SR*SL before subtraction */
    movsd   %xmm10, %xmm12
    mulsd   %xmm11, %xmm12        /* SR*SL */
    movsd   %xmm12, -344(%rbp)    /* SR*SL */
    subsd   %xmm11, %xmm10        /* SR - SL */
    movsd   %xmm10, -336(%rbp)    /* denom */

    /* Component 0: mass */
    movsd   -248(%rbp), %xmm1     /* F_L[0] */
    mulsd   -144(%rbp), %xmm1     /* SR*F_L[0] */
    movsd   -288(%rbp), %xmm2     /* F_R[0] */
    mulsd   -136(%rbp), %xmm2     /* SL*F_R[0] */
    subsd   %xmm2, %xmm1
    movsd   -344(%rbp), %xmm2     /* SR*SL */
    movsd   -208(%rbp), %xmm3     /* U_R[0] */
    subsd   -168(%rbp), %xmm3     /* U_R[0] - U_L[0] */
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    divsd   -336(%rbp), %xmm1
    movsd   %xmm1, (%rax)

    /* Component 1 */
    movsd   -256(%rbp), %xmm1
    mulsd   -144(%rbp), %xmm1
    movsd   -296(%rbp), %xmm2
    mulsd   -136(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   -344(%rbp), %xmm2
    movsd   -216(%rbp), %xmm3
    subsd   -176(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    divsd   -336(%rbp), %xmm1
    movsd   %xmm1, 8(%rax)

    /* Component 2 */
    movsd   -264(%rbp), %xmm1
    mulsd   -144(%rbp), %xmm1
    movsd   -304(%rbp), %xmm2
    mulsd   -136(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   -344(%rbp), %xmm2
    movsd   -224(%rbp), %xmm3
    subsd   -184(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    divsd   -336(%rbp), %xmm1
    movsd   %xmm1, 16(%rax)

    /* Component 3 */
    movsd   -272(%rbp), %xmm1
    mulsd   -144(%rbp), %xmm1
    movsd   -312(%rbp), %xmm2
    mulsd   -136(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   -344(%rbp), %xmm2
    movsd   -232(%rbp), %xmm3
    subsd   -192(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    divsd   -336(%rbp), %xmm1
    movsd   %xmm1, 24(%rax)

    /* Component 4 */
    movsd   -280(%rbp), %xmm1
    mulsd   -144(%rbp), %xmm1
    movsd   -320(%rbp), %xmm2
    mulsd   -136(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   -344(%rbp), %xmm2
    movsd   -240(%rbp), %xmm3
    subsd   -200(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    divsd   -336(%rbp), %xmm1
    movsd   %xmm1, 32(%rax)

    jmp     .next_face

.hlle_SL_gt_0:
    /* F = F_L */
    movq    %rbx, %rax
    imulq   $40, %rax
    addq    %r15, %rax
    movupd  -248(%rbp), %xmm1
    movupd  -264(%rbp), %xmm2
    movsd   -280(%rbp), %xmm3
    movupd  %xmm1, (%rax)
    movupd  %xmm2, 16(%rax)
    movsd   %xmm3, 32(%rax)
    jmp     .next_face

.hlle_SR_lt_0:
    /* F = F_R */
    movq    %rbx, %rax
    imulq   $40, %rax
    addq    %r15, %rax
    movupd  -288(%rbp), %xmm1
    movupd  -304(%rbp), %xmm2
    movsd   -320(%rbp), %xmm3
    movupd  %xmm1, (%rax)
    movupd  %xmm2, 16(%rax)
    movsd   %xmm3, 32(%rax)
    jmp     .next_face

/* ================================================================
 * Zero flux case
 * ================================================================ */
.zero_flux:
    movq    %rbx, %rax
    imulq   $40, %rax
    addq    %r15, %rax
    xorpd   %xmm0, %xmm0
    movupd  %xmm0, (%rax)
    movupd  %xmm0, 16(%rax)
    movsd   %xmm0, 32(%rax)

.next_face:
    incq    %rbx
    jmp     .loop_face

.loop_end:
    /* Restore callee-saved XMM registers */
    movups  0(%rsp), %xmm6
    movups  16(%rsp), %xmm7
    movups  32(%rsp), %xmm8
    movups  48(%rsp), %xmm9
    movups  64(%rsp), %xmm10
    movups  80(%rsp), %xmm11
    movups  96(%rsp), %xmm12
    movups  112(%rsp), %xmm13
    movups  128(%rsp), %xmm14
    movups  144(%rsp), %xmm15

    /* Epilogue */
    addq    $672, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spark_riemann, .-spark_riemann

.section .rodata
.align 8
.LC0:   .double 0.5
