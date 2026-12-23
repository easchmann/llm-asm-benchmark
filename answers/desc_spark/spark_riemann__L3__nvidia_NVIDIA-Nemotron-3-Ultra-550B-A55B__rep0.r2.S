/* spark_riemann.S - HLLC Riemann solver for 3D Euler equations */
/* GNU assembler, AT&T syntax, x86-64 Linux, System V ABI */

.text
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
    subq    $512, %rsp            /* stack space for locals (16-byte aligned) */

    /* Save arguments in stack slots */
    movq    %rdi, -8(%rbp)        /* n */
    movq    %rsi, -16(%rbp)       /* qm */
    movq    %rdx, -24(%rbp)       /* qp */
    movq    %rcx, -32(%rbp)       /* shock */
    movq    %r8,  -40(%rbp)       /* hybrid */
    movsd   %xmm0, -48(%rbp)      /* tiny */
    movq    %r9,  -56(%rbp)       /* flux */

    /* Load tiny into %xmm15 for fast access */
    movsd   -48(%rbp), %xmm15

    /* Prepare zero constant */
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, -64(%rbp)      /* zero */

    /* Loop index f in %r10, n in %rbx */
    xorq    %r10, %r10            /* f = 0 */
    movq    -8(%rbp), %rbx        /* n */

    /* Cache pointers in callee-saved registers */
    movq    -16(%rbp), %r12       /* qm */
    movq    -24(%rbp), %r13       /* qp */
    movq    -32(%rbp), %r14       /* shock */
    movq    -40(%rbp), %r15       /* hybrid */
    movq    -56(%rbp), %r11       /* flux */

.loop_face:
    cmpq    %r10, %rbx
    jge     .done

    /* Compute byte offsets: qp + 56*f, qm + 56*(f+1) */
    imulq   $56, %r10, %rax       /* %rax = 56*f */

    /* Load left state (cell f-1 right face) from qp */
    movsd   (%r13,%rax),          -80(%rbp)   /* rhoL */
    movsd   8(%r13,%rax),         -88(%rbp)   /* uL */
    movsd   16(%r13,%rax),        -96(%rbp)   /* vL */
    movsd   24(%r13,%rax),        -104(%rbp)  /* wL */
    movsd   32(%r13,%rax),        -112(%rbp)  /* pL */
    movsd   40(%r13,%rax),        -120(%rbp)  /* gammaL */
    movsd   48(%r13,%rax),        -128(%rbp)  /* e_intL */

    /* Load right state (cell f left face) from qm */
    leaq    56(%rax), %rdx        /* %rdx = 56*(f+1) */
    movsd   (%r12,%rdx),          -136(%rbp)  /* rhoR */
    movsd   8(%r12,%rdx),         -144(%rbp)  /* uR */
    movsd   16(%r12,%rdx),        -152(%rbp)  /* vR */
    movsd   24(%r12,%rdx),        -160(%rbp)  /* wR */
    movsd   32(%r12,%rdx),        -168(%rbp)  /* pR */
    movsd   40(%r12,%rdx),        -176(%rbp)  /* gammaR */
    movsd   48(%r12,%rdx),        -184(%rbp)  /* e_intR */

    /* Check if any density or pressure is in (0, tiny) */
    movsd   -80(%rbp), %xmm0      /* rhoL */
    ucomisd -64(%rbp), %xmm0
    jbe     .check_rhor           /* rhoL <= 0 */
    ucomisd %xmm0, %xmm15
    jb      .zero_flux            /* 0 < rhoL < tiny */

.check_rhor:
    movsd   -136(%rbp), %xmm0     /* rhoR */
    ucomisd -64(%rbp), %xmm0
    jbe     .check_pl
    ucomisd %xmm0, %xmm15
    jb      .zero_flux

.check_pl:
    movsd   -112(%rbp), %xmm0     /* pL */
    ucomisd -64(%rbp), %xmm0
    jbe     .check_pr
    ucomisd %xmm0, %xmm15
    jb      .zero_flux

.check_pr:
    movsd   -168(%rbp), %xmm0     /* pR */
    ucomisd -64(%rbp), %xmm0
    jbe     .compute_sound
    ucomisd %xmm0, %xmm15
    jb      .zero_flux

.zero_flux:
    /* Store zero flux for this face (5 doubles) */
    imulq   $40, %r10, %rax       /* flux offset = 40*f */
    movsd   -64(%rbp), (%r11,%rax)
    movsd   -64(%rbp), 8(%r11,%rax)
    movsd   -64(%rbp), 16(%r11,%rax)
    movsd   -64(%rbp), 24(%r11,%rax)
    movsd   -64(%rbp), 32(%r11,%rax)
    jmp     .next_face

.compute_sound:
    /* cL = sqrt(gammaL * pL / rhoL) */
    movsd   -120(%rbp), %xmm0
    mulsd   -112(%rbp), %xmm0
    divsd   -80(%rbp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, -192(%rbp)     /* cL */

    /* cR = sqrt(gammaR * pR / rhoR) */
    movsd   -176(%rbp), %xmm0
    mulsd   -168(%rbp), %xmm0
    divsd   -136(%rbp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, -200(%rbp)     /* cR */

    /* E_L = 0.5 * rhoL * (uL^2 + vL^2 + wL^2) + e_intL */
    movsd   -88(%rbp), %xmm0
    mulsd   %xmm0, %xmm0          /* uL^2 */
    movsd   -96(%rbp), %xmm1
    mulsd   %xmm1, %xmm1          /* vL^2 */
    addsd   %xmm1, %xmm0
    movsd   -104(%rbp), %xmm1
    mulsd   %xmm1, %xmm1          /* wL^2 */
    addsd   %xmm1, %xmm0
    mulsd   -80(%rbp), %xmm0
    mulsd   .LC0(%rip), %xmm0     /* *0.5 */
    addsd   -128(%rbp), %xmm0
    movsd   %xmm0, -208(%rbp)     /* E_L */

    /* E_R = 0.5 * rhoR * (uR^2 + vR^2 + wR^2) + e_intR */
    movsd   -144(%rbp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   -152(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   -160(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   -136(%rbp), %xmm0
    mulsd   .LC0(%rip), %xmm0
    addsd   -184(%rbp), %xmm0
    movsd   %xmm0, -216(%rbp)     /* E_R */

    /* Conserved vectors U_L = [rhoL, rhoL*uL, rhoL*vL, rhoL*wL, E_L] */
    movsd   -80(%rbp), -256(%rbp)           /* rhoL */
    movsd   -80(%rbp), %xmm0
    mulsd   -88(%rbp), %xmm0
    movsd   %xmm0, -248(%rbp)               /* rhoL*uL */
    movsd   -80(%rbp), %xmm0
    mulsd   -96(%rbp), %xmm0
    movsd   %xmm0, -240(%rbp)               /* rhoL*vL */
    movsd   -80(%rbp), %xmm0
    mulsd   -104(%rbp), %xmm0
    movsd   %xmm0, -232(%rbp)               /* rhoL*wL */
    movsd   -208(%rbp), -224(%rbp)          /* E_L */

    /* U_R = [rhoR, rhoR*uR, rhoR*vR, rhoR*wR, E_R] */
    movsd   -136(%rbp), -296(%rbp)          /* rhoR */
    movsd   -136(%rbp), %xmm0
    mulsd   -144(%rbp), %xmm0
    movsd   %xmm0, -288(%rbp)               /* rhoR*uR */
    movsd   -136(%rbp), %xmm0
    mulsd   -152(%rbp), %xmm0
    movsd   %xmm0, -280(%rbp)               /* rhoR*vR */
    movsd   -136(%rbp), %xmm0
    mulsd   -160(%rbp), %xmm0
    movsd   %xmm0, -272(%rbp)               /* rhoR*wR */
    movsd   -216(%rbp), -264(%rbp)          /* E_R */

    /* Physical fluxes F_L = [rhoL*uL, rhoL*uL^2+pL, rhoL*uL*vL, rhoL*uL*wL, (E_L+pL)*uL] */
    movsd   -80(%rbp), %xmm0
    mulsd   -88(%rbp), %xmm0
    movsd   %xmm0, -336(%rbp)               /* mass flux */
    mulsd   -88(%rbp), %xmm0                /* rhoL*uL^2 */
    addsd   -112(%rbp), %xmm0
    movsd   %xmm0, -328(%rbp)               /* x-momentum flux */
    movsd   -80(%rbp), %xmm0
    mulsd   -88(%rbp), %xmm0
    mulsd   -96(%rbp), %xmm0
    movsd   %xmm0, -320(%rbp)               /* y-momentum flux */
    movsd   -80(%rbp), %xmm0
    mulsd   -88(%rbp), %xmm0
    mulsd   -104(%rbp), %xmm0
    movsd   %xmm0, -312(%rbp)               /* z-momentum flux */
    movsd   -208(%rbp), %xmm0
    addsd   -112(%rbp), %xmm0
    mulsd   -88(%rbp), %xmm0
    movsd   %xmm0, -304(%rbp)               /* energy flux */

    /* F_R = [rhoR*uR, rhoR*uR^2+pR, rhoR*uR*vR, rhoR*uR*wR, (E_R+pR)*uR] */
    movsd   -136(%rbp), %xmm0
    mulsd   -144(%rbp), %xmm0
    movsd   %xmm0, -376(%rbp)
    mulsd   -144(%rbp), %xmm0
    addsd   -168(%rbp), %xmm0
    movsd   %xmm0, -368(%rbp)
    movsd   -136(%rbp), %xmm0
    mulsd   -144(%rbp), %xmm0
    mulsd   -152(%rbp), %xmm0
    movsd   %xmm0, -360(%rbp)
    movsd   -136(%rbp), %xmm0
    mulsd   -144(%rbp), %xmm0
    mulsd   -160(%rbp), %xmm0
    movsd   %xmm0, -352(%rbp)
    movsd   -216(%rbp), %xmm0
    addsd   -168(%rbp), %xmm0
    mulsd   -144(%rbp), %xmm0
    movsd   %xmm0, -344(%rbp)

    /* Wave speeds: SL = min(uL-cL, uR-cR), SR = max(uL+cL, uR+cR) */
    movsd   -88(%rbp), %xmm0
    subsd   -192(%rbp), %xmm0               /* uL - cL */
    movsd   -144(%rbp), %xmm1
    subsd   -200(%rbp), %xmm1               /* uR - cR */
    ucomisd %xmm1, %xmm0
    jbe     .sl_is_xmm0
    movsd   %xmm1, %xmm0
.sl_is_xmm0:
    movsd   %xmm0, -384(%rbp)               /* SL */

    movsd   -88(%rbp), %xmm0
    addsd   -192(%rbp), %xmm0               /* uL + cL */
    movsd   -144(%rbp), %xmm1
    addsd   -200(%rbp), %xmm1               /* uR + cR */
    ucomisd %xmm0, %xmm1
    jbe     .sr_is_xmm1
    movsd   %xmm0, %xmm1
.sr_is_xmm1:
    movsd   %xmm1, -392(%rbp)               /* SR */

    /* Check hybrid and shock flags */
    testq   %r15, %r15
    jz      .hllc

    /* Load shock flags for cell f-1 (index f) and cell f (index f+1) */
    movq    (%r14,%r10,8), %rax
    testq   %rax, %rax
    jne     .hllesolver
    movq    8(%r14,%r10,8), %rax
    testq   %rax, %rax
    jne     .hllesolver

.hllc:
    /* HLLC solver */
    movsd   -384(%rbp), %xmm0
    ucomisd -64(%rbp), %xmm0
    jae     .flux_left            /* SL >= 0 -> flux = F_L */

    /* Compute contact speed qs */
    /* qs = (rhoR*uR*(SR - uR) - rhoL*uL*(SL - uL) + pL - pR) / (rhoR*(SR - uR) - rhoL*(SL - uL)) */
    movsd   -392(%rbp), %xmm0
    subsd   -144(%rbp), %xmm0                 /* SR - uR */
    movsd   -288(%rbp), %xmm1                 /* rhoR*uR */
    mulsd   %xmm0, %xmm1                      /* rhoR*uR*(SR-uR) */

    movsd   -384(%rbp), %xmm0
    subsd   -88(%rbp), %xmm0                  /* SL - uL */
    movsd   -248(%rbp), %xmm2                 /* rhoL*uL */
    mulsd   %xmm0, %xmm2                      /* rhoL*uL*(SL-uL) */

    subsd   %xmm2, %xmm1                      /* numerator part 1 */
    movsd   -112(%rbp), %xmm0
    subsd   -168(%rbp), %xmm0                 /* pL - pR */
    addsd   %xmm0, %xmm1                      /* numerator */

    movsd   -136(%rbp), %xmm0
    mulsd   -392(%rbp), %xmm0
    movsd   -136(%rbp), %xmm2
    mulsd   -144(%rbp), %xmm2
    subsd   %xmm2, %xmm0                      /* rhoR*(SR-uR) */

    movsd   -80(%rbp), %xmm2
    mulsd   -384(%rbp), %xmm2
    movsd   -80(%rbp), %xmm3
    mulsd   -88(%rbp), %xmm3
    subsd   %xmm3, %xmm2                      /* rhoL*(SL-uL) */

    subsd   %xmm2, %xmm0                      /* denominator */
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -400(%rbp)                 /* qs */

    /* ps = rhoL*(SL - uL)*(qs - uL) + pL */
    movsd   -384(%rbp), %xmm0
    subsd   -88(%rbp), %xmm0                  /* SL - uL */
    movsd   -80(%rbp), %xmm1
    mulsd   %xmm0, %xmm1                      /* rhoL*(SL-uL) */
    movsd   -400(%rbp), %xmm0
    subsd   -88(%rbp), %xmm0                  /* qs - uL */
    mulsd   %xmm0, %xmm1
    addsd   -112(%rbp), %xmm1
    movsd   %xmm1, -408(%rbp)                 /* ps */

    /* Decide which side to use */
    movsd   -400(%rbp), %xmm0
    ucomisd -64(%rbp), %xmm0
    jae     .use_left             /* qs >= 0 -> left side, S = SL */

    movsd   -392(%rbp), %xmm0
    ucomisd -64(%rbp), %xmm0
    jae     .use_right            /* qs < 0 and SR >= 0 -> right side, S = SR */

    /* SR < 0 -> flux = F_R */
    jmp     .flux_right

.use_left:
    /* Left side: S = SL */
    movsd   -384(%rbp), %xmm7         /* S */
    movsd   -88(%rbp), %xmm8          /* u* = uL */
    movsd   -96(%rbp), %xmm9          /* v* = vL */
    movsd   -104(%rbp), %xmm10        /* w* = wL */
    movsd   -80(%rbp), %xmm11         /* rho* = rhoL */
    movsd   -112(%rbp), %xmm12        /* p* = pL */
    movsd   -208(%rbp), %xmm13        /* E* = E_L */
    movsd   -256(%rbp), %xmm14        /* U*_0 = rhoL */
    movsd   -248(%rbp), %xmm15        /* U*_1 = rhoL*uL */
    jmp     .compute_star

.use_right:
    /* Right side: S = SR */
    movsd   -392(%rbp), %xmm7         /* S */
    movsd   -144(%rbp), %xmm8         /* u* = uR */
    movsd   -152(%rbp), %xmm9         /* v* = vR */
    movsd   -160(%rbp), %xmm10        /* w* = wR */
    movsd   -136(%rbp), %xmm11        /* rho* = rhoR */
    movsd   -168(%rbp), %xmm12        /* p* = pR */
    movsd   -216(%rbp), %xmm13        /* E* = E_R */
    movsd   -296(%rbp), %xmm14        /* U*_0 = rhoR */
    movsd   -288(%rbp), %xmm15        /* U*_1 = rhoR*uR */
    /* v*, w*, E* conserved components for right side: */
    /* U*_2 = rhoR*vR at -280(%rbp) */
    /* U*_3 = rhoR*wR at -272(%rbp) */
    /* U*_4 = E_R at -264(%rbp) */
    /* We'll load them when needed */

.compute_star:
    /* r = (S - u*) / (S - qs) */
    movsd   %xmm7, %xmm0              /* S */
    subsd   %xmm8, %xmm0              /* S - u* */
    movsd   %xmm7, %xmm1
    subsd   -400(%rbp), %xmm1         /* S - qs */
    divsd   %xmm1, %xmm0
    movsd   %xmm0, -416(%rbp)         /* r */

    /* Star state conserved vector */
    /* rho_star = rho* * r */
    movsd   %xmm11, %xmm0
    mulsd   -416(%rbp), %xmm0
    movsd   %xmm0, -456(%rbp)         /* rho_star */

    /* u_star = qs */
    movsd   -400(%rbp), -448(%rbp)    /* u_star */

    /* v_star = v* * r */
    movsd   -416(%rbp), %xmm0
    mulsd   %xmm9, %xmm0
    movsd   %xmm0, -440(%rbp)         /* v_star */

    /* w_star = w* * r */
    movsd   -416(%rbp), %xmm0
    mulsd   %xmm10, %xmm0
    movsd   %xmm0, -432(%rbp)         /* w_star */

    /* E_star = E* * r + (ps*qs - p**u*) / (S - qs) */
    movsd   -408(%rbp), %xmm0         /* ps */
    mulsd   -400(%rbp), %xmm0         /* ps*qs */
    movsd   %xmm12, %xmm1             /* p* */
    mulsd   %xmm8, %xmm1              /* p* * u* */
    subsd   %xmm1, %xmm0              /* ps*qs - p*u* */
    movsd   %xmm7, %xmm1
    subsd   -400(%rbp), %xmm1         /* S - qs */
    divsd   %xmm1, %xmm0
    movsd   %xmm13, %xmm1             /* E* */
    mulsd   -416(%rbp), %xmm1         /* E* * r */
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -424(%rbp)         /* E_star */

    /* Flux = F* + S * (U_star - U*) */
    /* We need F* for chosen side. Compute from star state primitive variables. */
    /* F* = [rho_star*qs, rho_star*qs^2 + ps, rho_star*qs*v_star, rho_star*qs*w_star, (E_star + ps)*qs] */
    movsd   -456(%rbp), %xmm0         /* rho_star */
    mulsd   -400(%rbp), %xmm0         /* rho_star*qs */
    movsd   %xmm0, -472(%rbp)         /* F*_0 */
    mulsd   -400(%rbp), %xmm0         /* rho_star*qs^2 */
    addsd   -408(%rbp), %xmm0         /* + ps */
    movsd   %xmm0, -464(%rbp)         /* F*_1 */
    movsd   -456(%rbp), %xmm0
    mulsd   -400(%rbp), %xmm0
    mulsd   -440(%rbp), %xmm0
    movsd   %xmm0, -456(%rbp)         /* F*_2 (reuse) */
    movsd   -456(%rbp), %xmm0         /* wait, we overwrote rho_star. Need to reload. */
    /* Better: use different registers. Let's recompute carefully using stack slots. */
    /* We have rho_star at -456, u_star at -448, v_star at -440, w_star at -432, E_star at -424, ps at -408, qs at -400. */
    /* Compute F* components into stack slots -500..-480 */
    movsd   -456(%rbp), %xmm0
    mulsd   -400(%rbp), %xmm0
    movsd   %xmm0, -500(%rbp)         /* F*_0 */
    mulsd   -400(%rbp), %xmm0
    addsd   -408(%rbp), %xmm0
    movsd   %xmm0, -492(%rbp)         /* F*_1 */
    movsd   -456(%rbp), %xmm0
    mulsd   -400(%rbp), %xmm0
    mulsd   -440(%rbp), %xmm0
    movsd   %xmm0, -484(%rbp)         /* F*_2 */
    movsd   -456(%rbp), %xmm0
    mulsd   -400(%rbp), %xmm0
    mulsd   -432(%rbp), %xmm0
    movsd   %xmm0, -476(%rbp)         /* F*_3 */
    movsd   -424(%rbp), %xmm0
    addsd   -408(%rbp), %xmm0
    mulsd   -400(%rbp), %xmm0
    movsd   %xmm0, -468(%rbp)         /* F*_4 */

    /* Now compute flux = F* + S * (U_star - U*) */
    /* U_star = [rho_star, rho_star*qs, rho_star*v_star, rho_star*w_star, E_star] */
    /* But v_star = v* * r, w_star = w* * r, so rho_star*v_star = rho* * r * v* * r? Wait: */
    /* rho_star = rho* * r */
    /* v_star = v* * r */
    /* So rho_star * v_star = rho* * v* * r^2. However the formula says star state is (density*r, density*r*qs, density*v*r, density*w*r, E*r + ...). */
    /* So U_star_2 = rho* * v* * r = (rho* * v*) * r. But rho* * v* is the conserved v-momentum for that side. */
    /* Indeed: U*_2 = rho* * v*. So U_star_2 = U*_2 * r. Similarly U_star_3 = U*_3 * r. */
    /* U_star_0 = rho* * r = U*_0 * r */
    /* U_star_1 = rho* * qs (not rho* * u* * r). So U_star_1 is not simply U*_1 * r. */
    /* U_star_4 = E* * r + (ps*qs - p*u*)/(S - qs) = E_star. */
    /* So we can compute differences: */
    /* U_star - U* = [U*_0*(r-1), rho*qs - U*_1, U*_2*(r-1), U*_3*(r-1), E_star - U*_4] */
    /* Let's compute using saved U* components. */

    /* We have U*_0 in %xmm14, U*_1 in %xmm15. U*_2, U*_3, U*_4 need to be loaded based on side. */
    /* For left side: U*_2 at -240, U*_3 at -232, U*_4 at -224. */
    /* For right side: U*_2 at -280, U*_3 at -272, U*_4 at -264. */
    /* We'll load them now. */
    ucomisd -400(%rbp), -64(%rbp)     /* test qs >= 0 */
    jae     .star_left_flux

    /* Right side: load U*_2, U*_3, U*_4 */
    movsd   -280(%rbp), %xmm2         /* U*_2 = rhoR*vR */
    movsd   -272(%rbp), %xmm3         /* U*_3 = rhoR*wR */
    movsd   -264(%rbp), %xmm4         /* U*_4 = E_R */
    jmp     .star_flux_common

.star_left_flux:
    /* Left side: load U*_2, U*_3, U*_4 */
    movsd   -240(%rbp), %xmm2         /* U*_2 = rhoL*vL */
    movsd   -232(%rbp), %xmm3         /* U*_3 = rhoL*wL */
    movsd   -224(%rbp), %xmm4         /* U*_4 = E_L */

.star_flux_common:
    /* Now %xmm14 = U*_0, %xmm15 = U*_1, %xmm2 = U*_2, %xmm3 = U*_3, %xmm4 = U*_4 */
    /* r in -416(%rbp) */
    movsd   -416(%rbp), %xmm0         /* r */
    subsd   -64(%rbp), %xmm0          /* r - 1 (since zero is 0.0? Actually -64(%rbp) is 0.0) */
    /* Wait: -64(%rbp) is zero. So r - 1 = r - 1.0. Need constant 1.0. */
    /* We don't have 1.0 in memory. Let's compute r-1 using a register. */
    /* We can load 1.0 from .LC1 or compute via xorpd+add? Better to have a constant. */
    /* Let's add a constant 1.0 in .rodata. For now, use a register trick: */
    movsd   %xmm0, %xmm5              /* r */
    subsd   .LC1(%rip), %xmm0         /* r - 1.0 */
    /* U_star_0 - U*_0 = U*_0 * (r-1) */
    mulsd   %xmm14, %xmm0
    /* S * (U_star_0 - U*_0) */
    mulsd   %xmm7, %xmm0
    addsd   -500(%rbp), %xmm0         /* + F*_0 */
    movsd   %xmm0, -508(%rbp)         /* flux_0 */

    /* U_star_1 - U*_1 = rho*qs - U*_1 */
    movsd   -456(%rbp), %xmm0         /* rho_star = rho* * r */
    mulsd   -400(%rbp), %xmm0         /* rho_star * qs */
    subsd   %xmm15, %xmm0
    mulsd   %xmm7, %xmm0
    addsd   -492(%rbp), %xmm0
    movsd   %xmm0, -500(%rbp)         /* flux_1 (reuse) */

    /* U_star_2 - U*_2 = U*_2 * (r-1) */
    movsd   -416(%rbp), %xmm0
    subsd   .LC1(%rip), %xmm0
    mulsd   %xmm2, %xmm0
    mulsd   %xmm7, %xmm0
    addsd   -484(%rbp), %xmm0
    movsd   %xmm0, -492(%rbp)         /* flux_2 */

    /* U_star_3 - U*_3 = U*_3 * (r-1) */
    movsd   -416(%rbp), %xmm0
    subsd   .LC1(%rip), %xmm0
    mulsd   %xmm3, %xmm0
    mulsd   %xmm7, %xmm0
    addsd   -476(%rbp), %xmm0
    movsd   %xmm0, -484(%rbp)         /* flux_3 */

    /* U_star_4 - U*_4 = E_star - U*_4 */
    movsd   -424(%rbp), %xmm0
    subsd   %xmm4, %xmm0
    mulsd   %xmm7, %xmm0
    addsd   -468(%rbp), %xmm0
    movsd   %xmm0, -476(%rbp)         /* flux_4 */

    /* Store flux */
    imulq   $40, %r10, %rax
    movsd   -508(%rbp), (%r11,%rax)
    movsd   -500(%rbp), 8(%r11,%rax)
    movsd   -492(%rbp), 16(%r11,%rax)
    movsd   -484(%rbp), 24(%r11,%rax)
    movsd   -476(%rbp), 32(%r11,%rax)
    jmp     .next_face

.flux_left:
    /* Flux = F_L */
    imulq   $40, %r10, %rax
    movsd   -336(%rbp), (%r11,%rax)
    movsd   -328(%rbp), 8(%r11,%rax)
    movsd   -320(%rbp), 16(%r11,%rax)
    movsd   -312(%rbp), 24(%r11,%rax)
    movsd   -304(%rbp), 32(%r11,%rax)
    jmp     .next_face

.flux_right:
    /* Flux = F_R */
    imulq   $40, %r10, %rax
    movsd   -376(%rbp), (%r11,%rax)
    movsd   -368(%rbp), 8(%r11,%rax)
    movsd   -360(%rbp), 16(%r11,%rax)
    movsd   -352(%rbp), 24(%r11,%rax)
    movsd   -344(%rbp), 32(%r11,%rax)
    jmp     .next_face

.hllesolver:
    /* HLLE flux */
    movsd   -384(%rbp), %xmm0         /* SL */
    ucomisd -64(%rbp), %xmm0
    jae     .flux_left                /* SL > 0 */

    movsd   -392(%rbp), %xmm0         /* SR */
    ucomisd -64(%rbp), %xmm0
    jb      .flux_right               /* SR < 0 */

    /* HLLE formula: (SR * F_L - SL * F_R + SR * SL * (U_R - U_L)) / (SR - SL) */
    /* Compute SR - SL */
    movsd   -392(%rbp), %xmm0
    subsd   -384(%rbp), %xmm0
    movsd   %xmm0, -416(%rbp)         /* denom = SR - SL */

    /* Compute SR * F_L - SL * F_R + SR * SL * (U_R - U_L) for each component */
    /* We'll do component by component. */
    /* Component 0: mass */
    movsd   -392(%rbp), %xmm0         /* SR */
    mulsd   -336(%rbp), %xmm0         /* SR * F_L_0 */
    movsd   -384(%rbp), %xmm1         /* SL */
    mulsd   -376(%rbp), %xmm1         /* SL * F_R_0 */
    subsd   %xmm1, %xmm0
    movsd   -392(%rbp), %xmm1
    mulsd   -384(%rbp), %xmm1         /* SR * SL */
    movsd   -296(%rbp), %xmm2         /* U_R_0 = rhoR */
    subsd   -256(%rbp), %xmm2         /* U_R_0 - U_L_0 */
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    divsd   -416(%rbp), %xmm0
    movsd   %xmm0, -508(%rbp)         /* flux_0 */

    /* Component 1: x-momentum */
    movsd   -392(%rbp), %xmm0
    mulsd   -328(%rbp), %xmm0
    movsd   -384(%rbp), %xmm1
    mulsd   -368(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   -392(%rbp), %xmm1
    mulsd   -384(%rbp), %xmm1
    movsd   -288(%rbp), %xmm2         /* U_R_1 = rhoR*uR */
    subsd   -248(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    divsd   -416(%rbp), %xmm0
    movsd   %xmm0, -500(%rbp)

    /* Component 2: y-momentum */
    movsd   -392(%rbp), %xmm0
    mulsd   -320(%rbp), %xmm0
    movsd   -384(%rbp), %xmm1
    mulsd   -360(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   -392(%rbp), %xmm1
    mulsd   -384(%rbp), %xmm1
    movsd   -280(%rbp), %xmm2         /* U_R_2 = rhoR*vR */
    subsd   -240(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    divsd   -416(%rbp), %xmm0
    movsd   %xmm0, -492(%rbp)

    /* Component 3: z-momentum */
    movsd   -392(%rbp), %xmm0
    mulsd   -312(%rbp), %xmm0
    movsd   -384(%rbp), %xmm1
    mulsd   -352(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   -392(%rbp), %xmm1
    mulsd   -384(%rbp), %xmm1
    movsd   -272(%rbp), %xmm2         /* U_R_3 = rhoR*wR */
    subsd   -232(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    divsd   -416(%rbp), %xmm0
    movsd   %xmm0, -484(%rbp)

    /* Component 4: energy */
    movsd   -392(%rbp), %xmm0
    mulsd   -304(%rbp), %xmm0
    movsd   -384(%rbp), %xmm1
    mulsd   -344(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   -392(%rbp), %xmm1
    mulsd   -384(%rbp), %xmm1
    movsd   -264(%rbp), %xmm2         /* U_R_4 = E_R */
    subsd   -224(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    divsd   -416(%rbp), %xmm0
    movsd   %xmm0, -476(%rbp)

    /* Store HLLE flux */
    imulq   $40, %r10, %rax
    movsd   -508(%rbp), (%r11,%rax)
    movsd   -500(%rbp), 8(%r11,%rax)
    movsd   -492(%rbp), 16(%r11,%rax)
    movsd   -484(%rbp), 24(%r11,%rax)
    movsd   -476(%rbp), 32(%r11,%rax)

.next_face:
    incq    %r10
    jmp     .loop_face

.done:
    /* Epilogue */
    addq    $512, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.align 8
.LC0:
    .long 0, 0x3fe00000   /* 0.5 as double */
.LC1:
    .long 0, 0x3ff00000   /* 1.0 as double */

.size spark_riemann, .-spark_riemann
