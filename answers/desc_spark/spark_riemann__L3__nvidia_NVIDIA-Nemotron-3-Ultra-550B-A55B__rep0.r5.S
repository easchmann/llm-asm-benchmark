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
    subq    $1024, %rsp           /* stack space for locals (16-byte aligned) */

    /* Save arguments in local stack slots (offsets from %rsp) */
    movq    %rdi, 0(%rsp)         /* n */
    movq    %rsi, 8(%rsp)         /* qm */
    movq    %rdx, 16(%rsp)        /* qp */
    movq    %rcx, 24(%rsp)        /* shock */
    movq    %r8,  32(%rsp)        /* hybrid */
    movsd   %xmm0, 40(%rsp)       /* tiny */
    movq    %r9,  48(%rsp)        /* flux */

    /* Load constants into stack slots */
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 8(%rsp)        /* zero */
    movsd   .LC1(%rip), %xmm0     /* 1.0 */
    movsd   %xmm0, 16(%rsp)       /* one */
    movsd   .LC0(%rip), %xmm0     /* 0.5 */
    movsd   %xmm0, 24(%rsp)       /* half */

    /* Loop index f in %r10, n in %rbx */
    xorq    %r10, %r10            /* f = 0 */
    movq    0(%rsp), %rbx         /* n */

    /* Cache pointers in callee-saved registers */
    movq    8(%rsp), %r12         /* qm */
    movq    16(%rsp), %r13        /* qp */
    movq    24(%rsp), %r14        /* shock */
    movq    32(%rsp), %r15        /* hybrid */
    movq    48(%rsp), %r11        /* flux */

.loop_face:
    cmpq    %rbx, %r10
    jg      .done                 /* loop for f = 0 .. n (inclusive) */

    /* Compute byte offsets: qp + 56*f, qm + 56*(f+1) */
    imulq   $56, %r10, %rax       /* %rax = 56*f */

    /* Load left state (cell f-1 right face) from qp */
    movsd   (%r13,%rax), %xmm0
    movsd   %xmm0, 32(%rsp)       /* rhoL */
    movsd   8(%r13,%rax), %xmm0
    movsd   %xmm0, 40(%rsp)       /* uL */
    movsd   16(%r13,%rax), %xmm0
    movsd   %xmm0, 48(%rsp)       /* vL */
    movsd   24(%r13,%rax), %xmm0
    movsd   %xmm0, 56(%rsp)       /* wL */
    movsd   32(%r13,%rax), %xmm0
    movsd   %xmm0, 64(%rsp)       /* pL */
    movsd   40(%r13,%rax), %xmm0
    movsd   %xmm0, 72(%rsp)       /* gammaL */
    movsd   48(%r13,%rax), %xmm0
    movsd   %xmm0, 80(%rsp)       /* e_intL */

    /* Load right state (cell f left face) from qm */
    leaq    56(%rax), %rdx        /* %rdx = 56*(f+1) */
    movsd   (%r12,%rdx), %xmm0
    movsd   %xmm0, 88(%rsp)       /* rhoR */
    movsd   8(%r12,%rdx), %xmm0
    movsd   %xmm0, 96(%rsp)       /* uR */
    movsd   16(%r12,%rdx), %xmm0
    movsd   %xmm0, 104(%rsp)      /* vR */
    movsd   24(%r12,%rdx), %xmm0
    movsd   %xmm0, 112(%rsp)      /* wR */
    movsd   32(%r12,%rdx), %xmm0
    movsd   %xmm0, 120(%rsp)      /* pR */
    movsd   40(%r12,%rdx), %xmm0
    movsd   %xmm0, 128(%rsp)      /* gammaR */
    movsd   48(%r12,%rdx), %xmm0
    movsd   %xmm0, 136(%rsp)      /* e_intR */

    /* Check if any density or pressure is in (0, tiny) */
    movsd   32(%rsp), %xmm0       /* rhoL */
    ucomisd 8(%rsp), %xmm0        /* compare with zero */
    jbe     .check_rhor           /* rhoL <= 0 */
    ucomisd %xmm0, 40(%rsp)       /* compare with tiny */
    jb      .zero_flux            /* 0 < rhoL < tiny */

.check_rhor:
    movsd   88(%rsp), %xmm0       /* rhoR */
    ucomisd 8(%rsp), %xmm0
    jbe     .check_pl
    ucomisd %xmm0, 40(%rsp)
    jb      .zero_flux

.check_pl:
    movsd   64(%rsp), %xmm0       /* pL */
    ucomisd 8(%rsp), %xmm0
    jbe     .check_pr
    ucomisd %xmm0, 40(%rsp)
    jb      .zero_flux

.check_pr:
    movsd   120(%rsp), %xmm0      /* pR */
    ucomisd 8(%rsp), %xmm0
    jbe     .compute_sound
    ucomisd %xmm0, 40(%rsp)
    jb      .zero_flux

.zero_flux:
    /* Store zero flux for this face (5 doubles) */
    imulq   $40, %r10, %rax       /* flux offset = 40*f */
    movsd   8(%rsp), %xmm0        /* zero */
    movsd   %xmm0, (%r11,%rax)
    movsd   %xmm0, 8(%r11,%rax)
    movsd   %xmm0, 16(%r11,%rax)
    movsd   %xmm0, 24(%r11,%rax)
    movsd   %xmm0, 32(%r11,%rax)
    jmp     .next_face

.compute_sound:
    /* cL = sqrt(gammaL * pL / rhoL) */
    movsd   72(%rsp), %xmm0
    mulsd   64(%rsp), %xmm0
    divsd   32(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 144(%rsp)      /* cL */

    /* cR = sqrt(gammaR * pR / rhoR) */
    movsd   128(%rsp), %xmm0
    mulsd   120(%rsp), %xmm0
    divsd   88(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 152(%rsp)      /* cR */

    /* E_L = 0.5 * rhoL * (uL^2 + vL^2 + wL^2) + e_intL */
    movsd   40(%rsp), %xmm0
    mulsd   %xmm0, %xmm0          /* uL^2 */
    movsd   48(%rsp), %xmm1
    mulsd   %xmm1, %xmm1          /* vL^2 */
    addsd   %xmm1, %xmm0
    movsd   56(%rsp), %xmm1
    mulsd   %xmm1, %xmm1          /* wL^2 */
    addsd   %xmm1, %xmm0
    mulsd   32(%rsp), %xmm0
    mulsd   24(%rsp), %xmm0       /* *0.5 */
    addsd   80(%rsp), %xmm0
    movsd   %xmm0, 160(%rsp)      /* E_L */

    /* E_R = 0.5 * rhoR * (uR^2 + vR^2 + wR^2) + e_intR */
    movsd   96(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   104(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   112(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   88(%rsp), %xmm0
    mulsd   24(%rsp), %xmm0
    addsd   136(%rsp), %xmm0
    movsd   %xmm0, 168(%rsp)      /* E_R */

    /* Conserved vectors U_L = [rhoL, rhoL*uL, rhoL*vL, rhoL*wL, E_L] */
    movsd   32(%rsp), %xmm0
    movsd   %xmm0, 176(%rsp)      /* U_L[0] */
    mulsd   40(%rsp), %xmm0
    movsd   %xmm0, 184(%rsp)      /* U_L[1] */
    movsd   32(%rsp), %xmm0
    mulsd   48(%rsp), %xmm0
    movsd   %xmm0, 192(%rsp)      /* U_L[2] */
    movsd   32(%rsp), %xmm0
    mulsd   56(%rsp), %xmm0
    movsd   %xmm0, 200(%rsp)      /* U_L[3] */
    movsd   160(%rsp), %xmm0
    movsd   %xmm0, 208(%rsp)      /* U_L[4] */

    /* U_R = [rhoR, rhoR*uR, rhoR*vR, rhoR*wR, E_R] */
    movsd   88(%rsp), %xmm0
    movsd   %xmm0, 216(%rsp)      /* U_R[0] */
    mulsd   96(%rsp), %xmm0
    movsd   %xmm0, 224(%rsp)      /* U_R[1] */
    movsd   88(%rsp), %xmm0
    mulsd   104(%rsp), %xmm0
    movsd   %xmm0, 232(%rsp)      /* U_R[2] */
    movsd   88(%rsp), %xmm0
    mulsd   112(%rsp), %xmm0
    movsd   %xmm0, 240(%rsp)      /* U_R[3] */
    movsd   168(%rsp), %xmm0
    movsd   %xmm0, 248(%rsp)      /* U_R[4] */

    /* Physical fluxes F_L = [rhoL*uL, rhoL*uL^2+pL, rhoL*uL*vL, rhoL*uL*wL, (E_L+pL)*uL] */
    movsd   32(%rsp), %xmm0
    mulsd   40(%rsp), %xmm0
    movsd   %xmm0, 256(%rsp)      /* F_L[0] */
    mulsd   40(%rsp), %xmm0       /* rhoL*uL^2 */
    addsd   64(%rsp), %xmm0
    movsd   %xmm0, 264(%rsp)      /* F_L[1] */
    movsd   32(%rsp), %xmm0
    mulsd   40(%rsp), %xmm0
    mulsd   48(%rsp), %xmm0
    movsd   %xmm0, 272(%rsp)      /* F_L[2] */
    movsd   32(%rsp), %xmm0
    mulsd   40(%rsp), %xmm0
    mulsd   56(%rsp), %xmm0
    movsd   %xmm0, 280(%rsp)      /* F_L[3] */
    movsd   160(%rsp), %xmm0
    addsd   64(%rsp), %xmm0
    mulsd   40(%rsp), %xmm0
    movsd   %xmm0, 288(%rsp)      /* F_L[4] */

    /* F_R = [rhoR*uR, rhoR*uR^2+pR, rhoR*uR*vR, rhoR*uR*wR, (E_R+pR)*uR] */
    movsd   88(%rsp), %xmm0
    mulsd   96(%rsp), %xmm0
    movsd   %xmm0, 296(%rsp)      /* F_R[0] */
    mulsd   96(%rsp), %xmm0
    addsd   120(%rsp), %xmm0
    movsd   %xmm0, 304(%rsp)      /* F_R[1] */
    movsd   88(%rsp), %xmm0
    mulsd   96(%rsp), %xmm0
    mulsd   104(%rsp), %xmm0
    movsd   %xmm0, 312(%rsp)      /* F_R[2] */
    movsd   88(%rsp), %xmm0
    mulsd   96(%rsp), %xmm0
    mulsd   112(%rsp), %xmm0
    movsd   %xmm0, 320(%rsp)      /* F_R[3] */
    movsd   168(%rsp), %xmm0
    addsd   120(%rsp), %xmm0
    mulsd   96(%rsp), %xmm0
    movsd   %xmm0, 328(%rsp)      /* F_R[4] */

    /* Wave speeds: SL = min(uL-cL, uR-cR), SR = max(uL+cL, uR+cR) */
    movsd   40(%rsp), %xmm0
    subsd   144(%rsp), %xmm0      /* uL - cL */
    movsd   96(%rsp), %xmm1
    subsd   152(%rsp), %xmm1      /* uR - cR */
    ucomisd %xmm1, %xmm0
    jbe     .sl_is_xmm0
    movsd   %xmm1, %xmm0
.sl_is_xmm0:
    movsd   %xmm0, 336(%rsp)      /* SL */

    movsd   40(%rsp), %xmm0
    addsd   144(%rsp), %xmm0      /* uL + cL */
    movsd   96(%rsp), %xmm1
    addsd   152(%rsp), %xmm1      /* uR + cR */
    ucomisd %xmm0, %xmm1
    jbe     .sr_is_xmm1
    movsd   %xmm0, %xmm1
.sr_is_xmm1:
    movsd   %xmm1, 344(%rsp)      /* SR */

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
    movsd   336(%rsp), %xmm0      /* SL */
    ucomisd 8(%rsp), %xmm0
    jae     .flux_left            /* SL >= 0 -> flux = F_L */

    /* Compute contact speed qs */
    /* qs = (rhoR*uR*(SR - uR) - rhoL*uL*(SL - uL) + pL - pR) / (rhoR*(SR - uR) - rhoL*(SL - uL)) */
    movsd   344(%rsp), %xmm0      /* SR */
    subsd   96(%rsp), %xmm0       /* SR - uR */
    movsd   224(%rsp), %xmm1      /* rhoR*uR */
    mulsd   %xmm0, %xmm1          /* rhoR*uR*(SR-uR) */

    movsd   336(%rsp), %xmm0      /* SL */
    subsd   40(%rsp), %xmm0       /* SL - uL */
    movsd   184(%rsp), %xmm2      /* rhoL*uL */
    mulsd   %xmm0, %xmm2          /* rhoL*uL*(SL-uL) */

    subsd   %xmm2, %xmm1          /* numerator part 1 */
    movsd   64(%rsp), %xmm0
    subsd   120(%rsp), %xmm0      /* pL - pR */
    addsd   %xmm0, %xmm1          /* numerator */

    movsd   88(%rsp), %xmm0
    mulsd   344(%rsp), %xmm0
    movsd   88(%rsp), %xmm2
    mulsd   96(%rsp), %xmm2
    subsd   %xmm2, %xmm0          /* rhoR*(SR-uR) */

    movsd   32(%rsp), %xmm2
    mulsd   336(%rsp), %xmm2
    movsd   32(%rsp), %xmm3
    mulsd   40(%rsp), %xmm3
    subsd   %xmm3, %xmm2          /* rhoL*(SL-uL) */

    subsd   %xmm2, %xmm0          /* denominator */
    divsd   %xmm0, %xmm1
    movsd   %xmm1, 352(%rsp)      /* qs */

    /* ps = rhoL*(SL - uL)*(qs - uL) + pL */
    movsd   336(%rsp), %xmm0
    subsd   40(%rsp), %xmm0       /* SL - uL */
    movsd   32(%rsp), %xmm1
    mulsd   %xmm0, %xmm1          /* rhoL*(SL-uL) */
    movsd   352(%rsp), %xmm0
    subsd   40(%rsp), %xmm0       /* qs - uL */
    mulsd   %xmm0, %xmm1
    addsd   64(%rsp), %xmm1
    movsd   %xmm1, 360(%rsp)      /* ps */

    /* Decide which side to use */
    movsd   352(%rsp), %xmm0
    ucomisd 8(%rsp), %xmm0
    jae     .use_left             /* qs >= 0 -> left side, S = SL */

    movsd   344(%rsp), %xmm0
    ucomisd 8(%rsp), %xmm0
    jae     .use_right            /* qs < 0 and SR >= 0 -> right side, S = SR */

    /* SR < 0 -> flux = F_R */
    jmp     .flux_right

.use_left:
    /* Left side: S = SL */
    movsd   336(%rsp), %xmm7      /* S */
    movsd   40(%rsp), %xmm8       /* u* = uL */
    movsd   48(%rsp), %xmm9       /* v* = vL */
    movsd   56(%rsp), %xmm10      /* w* = wL */
    movsd   32(%rsp), %xmm11      /* rho* = rhoL */
    movsd   64(%rsp), %xmm12      /* p* = pL */
    movsd   160(%rsp), %xmm13     /* E* = E_L */
    movsd   176(%rsp), %xmm14     /* U*_0 = rhoL */
    movsd   184(%rsp), %xmm15     /* U*_1 = rhoL*uL */
    /* U*_2 = rhoL*vL at 192(%rsp) */
    /* U*_3 = rhoL*wL at 200(%rsp) */
    /* U*_4 = E_L at 208(%rsp) */
    jmp     .compute_star

.use_right:
    /* Right side: S = SR */
    movsd   344(%rsp), %xmm7      /* S */
    movsd   96(%rsp), %xmm8       /* u* = uR */
    movsd   104(%rsp), %xmm9      /* v* = vR */
    movsd   112(%rsp), %xmm10     /* w* = wR */
    movsd   88(%rsp), %xmm11      /* rho* = rhoR */
    movsd   120(%rsp), %xmm12     /* p* = pR */
    movsd   168(%rsp), %xmm13     /* E* = E_R */
    movsd   216(%rsp), %xmm14     /* U*_0 = rhoR */
    movsd   224(%rsp), %xmm15     /* U*_1 = rhoR*uR */
    /* U*_2 = rhoR*vR at 232(%rsp) */
    /* U*_3 = rhoR*wR at 240(%rsp) */
    /* U*_4 = E_R at 248(%rsp) */

.compute_star:
    /* r = (S - u*) / (S - qs) */
    movsd   %xmm7, %xmm0          /* S */
    subsd   %xmm8, %xmm0          /* S - u* */
    movsd   %xmm7, %xmm1
    subsd   352(%rsp), %xmm1      /* S - qs */
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 368(%rsp)      /* r */

    /* Star state conserved vector */
    /* rho_star = rho* * r */
    movsd   %xmm11, %xmm0
    mulsd   368(%rsp), %xmm0
    movsd   %xmm0, 376(%rsp)      /* rho_star */

    /* u_star = qs */
    movsd   352(%rsp), %xmm0
    movsd   %xmm0, 384(%rsp)      /* u_star */

    /* v_star = v* * r */
    movsd   368(%rsp), %xmm0
    mulsd   %xmm9, %xmm0
    movsd   %xmm0, 392(%rsp)      /* v_star */

    /* w_star = w* * r */
    movsd   368(%rsp), %xmm0
    mulsd   %xmm10, %xmm0
    movsd   %xmm0, 400(%rsp)      /* w_star */

    /* E_star = E* * r + (ps*qs - p**u*) / (S - qs) */
    movsd   360(%rsp), %xmm0      /* ps */
    mulsd   352(%rsp), %xmm0      /* ps*qs */
    movsd   %xmm12, %xmm1         /* p* */
    mulsd   %xmm8, %xmm1          /* p* * u* */
    subsd   %xmm1, %xmm0          /* ps*qs - p*u* */
    movsd   %xmm7, %xmm1
    subsd   352(%rsp), %xmm1      /* S - qs */
    divsd   %xmm1, %xmm0
    movsd   %xmm13, %xmm1         /* E* */
    mulsd   368(%rsp), %xmm1      /* E* * r */
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 408(%rsp)      /* E_star */

    /* Flux = F* + S * (U_star - U*) */
    /* Compute F* components into stack slots 416..448 */
    movsd   376(%rsp), %xmm0      /* rho_star */
    mulsd   352(%rsp), %xmm0      /* rho_star*qs */
    movsd   %xmm0, 416(%rsp)      /* F*_0 */
    mulsd   352(%rsp), %xmm0      /* rho_star*qs^2 */
    addsd   360(%rsp), %xmm0      /* + ps */
    movsd   %xmm0, 424(%rsp)      /* F*_1 */
    movsd   376(%rsp), %xmm0
    mulsd   352(%rsp), %xmm0
    mulsd   392(%rsp), %xmm0
    movsd   %xmm0, 432(%rsp)      /* F*_2 */
    movsd   376(%rsp), %xmm0
    mulsd   352(%rsp), %xmm0
    mulsd   400(%rsp), %xmm0
    movsd   %xmm0, 440(%rsp)      /* F*_3 */
    movsd   408(%rsp), %xmm0      /* E_star */
    addsd   360(%rsp), %xmm0
    mulsd   352(%rsp), %xmm0
    movsd   %xmm0, 448(%rsp)      /* F*_4 */

    /* Now compute flux = F* + S * (U_star - U*) */
    /* Load U*_2, U*_3, U*_4 based on side */
    movsd   352(%rsp), %xmm0      /* qs */
    ucomisd 8(%rsp), %xmm0        /* test qs >= 0 */
    jae     .star_left_flux

    /* Right side: load U*_2, U*_3, U*_4 */
    movsd   232(%rsp), %xmm2      /* U*_2 = rhoR*vR */
    movsd   240(%rsp), %xmm3      /* U*_3 = rhoR*wR */
    movsd   248(%rsp), %xmm4      /* U*_4 = E_R */
    jmp     .star_flux_common

.star_left_flux:
    /* Left side: load U*_2, U*_3, U*_4 */
    movsd   192(%rsp), %xmm2      /* U*_2 = rhoL*vL */
    movsd   200(%rsp), %xmm3      /* U*_3 = rhoL*wL */
    movsd   208(%rsp), %xmm4      /* U*_4 = E_L */

.star_flux_common:
    /* Now %xmm14 = U*_0, %xmm15 = U*_1, %xmm2 = U*_2, %xmm3 = U*_3, %xmm4 = U*_4 */
    /* r in 368(%rsp) */
    movsd   368(%rsp), %xmm0      /* r */
    subsd   16(%rsp), %xmm0       /* r - 1.0 */
    /* U_star_0 - U*_0 = U*_0 * (r-1) */
    mulsd   %xmm14, %xmm0
    /* S * (U_star_0 - U*_0) */
    mulsd   %xmm7, %xmm0
    addsd   416(%rsp), %xmm0      /* + F*_0 */
    movsd   %xmm0, 464(%rsp)      /* flux_0 */

    /* U_star_1 - U*_1 = rho_star*qs - U*_1 */
    movsd   376(%rsp), %xmm0      /* rho_star */
    mulsd   352(%rsp), %xmm0      /* rho_star * qs */
    subsd   %xmm15, %xmm0
    mulsd   %xmm7, %xmm0
    addsd   424(%rsp), %xmm0
    movsd   %xmm0, 472(%rsp)      /* flux_1 */

    /* U_star_2 - U*_2 = U*_2 * (r-1) */
    movsd   368(%rsp), %xmm0
    subsd   16(%rsp), %xmm0
    mulsd   %xmm2, %xmm0
    mulsd   %xmm7, %xmm0
    addsd   432(%rsp), %xmm0
    movsd   %xmm0, 480(%rsp)      /* flux_2 */

    /* U_star_3 - U*_3 = U*_3 * (r-1) */
    movsd   368(%rsp), %xmm0
    subsd   16(%rsp), %xmm0
    mulsd   %xmm3, %xmm0
    mulsd   %xmm7, %xmm0
    addsd   440(%rsp), %xmm0
    movsd   %xmm0, 488(%rsp)      /* flux_3 */

    /* U_star_4 - U*_4 = E_star - U*_4 */
    movsd   408(%rsp), %xmm0
    subsd   %xmm4, %xmm0
    mulsd   %xmm7, %xmm0
    addsd   448(%rsp), %xmm0
    movsd   %xmm0, 496(%rsp)      /* flux_4 */

    /* Store flux */
    imulq   $40, %r10, %rax
    movsd   464(%rsp), %xmm0
    movsd   %xmm0, (%r11,%rax)
    movsd   472(%rsp), %xmm0
    movsd   %xmm0, 8(%r11,%rax)
    movsd   480(%rsp), %xmm0
    movsd   %xmm0, 16(%r11,%rax)
    movsd   488(%rsp), %xmm0
    movsd   %xmm0, 24(%r11,%rax)
    movsd   496(%rsp), %xmm0
    movsd   %xmm0, 32(%r11,%rax)
    jmp     .next_face

.flux_left:
    /* Flux = F_L */
    imulq   $40, %r10, %rax
    movsd   256(%rsp), %xmm0
    movsd   %xmm0, (%r11,%rax)
    movsd   264(%rsp), %xmm0
    movsd   %xmm0, 8(%r11,%rax)
    movsd   272(%rsp), %xmm0
    movsd   %xmm0, 16(%r11,%rax)
    movsd   280(%rsp), %xmm0
    movsd   %xmm0, 24(%r11,%rax)
    movsd   288(%rsp), %xmm0
    movsd   %xmm0, 32(%r11,%rax)
    jmp     .next_face

.flux_right:
    /* Flux = F_R */
    imulq   $40, %r10, %rax
    movsd   296(%rsp), %xmm0
    movsd   %xmm0, (%r11,%rax)
    movsd   304(%rsp), %xmm0
    movsd   %xmm0, 8(%r11,%rax)
    movsd   312(%rsp), %xmm0
    movsd   %xmm0, 16(%r11,%rax)
    movsd   320(%rsp), %xmm0
    movsd   %xmm0, 24(%r11,%rax)
    movsd   328(%rsp), %xmm0
    movsd   %xmm0, 32(%r11,%rax)
    jmp     .next_face

.hllesolver:
    /* HLLE flux */
    movsd   336(%rsp), %xmm0      /* SL */
    ucomisd 8(%rsp), %xmm0
    jae     .flux_left            /* SL > 0 */

    movsd   344(%rsp), %xmm0      /* SR */
    ucomisd 8(%rsp), %xmm0
    jb      .flux_right           /* SR < 0 */

    /* HLLE formula: (SR * F_L - SL * F_R + SR * SL * (U_R - U_L)) / (SR - SL) */
    /* Compute SR - SL */
    movsd   344(%rsp), %xmm0
    subsd   336(%rsp), %xmm0
    movsd   %xmm0, 456(%rsp)      /* denom = SR - SL */

    /* Component 0: mass */
    movsd   344(%rsp), %xmm0      /* SR */
    mulsd   256(%rsp), %xmm0      /* SR * F_L_0 */
    movsd   336(%rsp), %xmm1      /* SL */
    mulsd   296(%rsp), %xmm1      /* SL * F_R_0 */
    subsd   %xmm1, %xmm0
    movsd   344(%rsp), %xmm1
    mulsd   336(%rsp), %xmm1      /* SR * SL */
    movsd   216(%rsp), %xmm2      /* U_R_0 = rhoR */
    subsd   176(%rsp), %xmm2      /* U_R_0 - U_L_0 */
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    divsd   456(%rsp), %xmm0
    movsd   %xmm0, 464(%rsp)      /* flux_0 */

    /* Component 1: x-momentum */
    movsd   344(%rsp), %xmm0
    mulsd   264(%rsp), %xmm0
    movsd   336(%rsp), %xmm1
    mulsd   304(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   344(%rsp), %xmm1
    mulsd   336(%rsp), %xmm1
    movsd   224(%rsp), %xmm2      /* U_R_1 = rhoR*uR */
    subsd   184(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    divsd   456(%rsp), %xmm0
    movsd   %xmm0, 472(%rsp)

    /* Component 2: y-momentum */
    movsd   344(%rsp), %xmm0
    mulsd   272(%rsp), %xmm0
    movsd   336(%rsp), %xmm1
    mulsd   312(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   344(%rsp), %xmm1
    mulsd   336(%rsp), %xmm1
    movsd   232(%rsp), %xmm2      /* U_R_2 = rhoR*vR */
    subsd   192(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    divsd   456(%rsp), %xmm0
    movsd   %xmm0, 480(%rsp)

    /* Component 3: z-momentum */
    movsd   344(%rsp), %xmm0
    mulsd   280(%rsp), %xmm0
    movsd   336(%rsp), %xmm1
    mulsd   320(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   344(%rsp), %xmm1
    mulsd   336(%rsp), %xmm1
    movsd   240(%rsp), %xmm2      /* U_R_3 = rhoR*wR */
    subsd   200(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    divsd   456(%rsp), %xmm0
    movsd   %xmm0, 488(%rsp)

    /* Component 4: energy */
    movsd   344(%rsp), %xmm0
    mulsd   288(%rsp), %xmm0
    movsd   336(%rsp), %xmm1
    mulsd   328(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   344(%rsp), %xmm1
    mulsd   336(%rsp), %xmm1
    movsd   248(%rsp), %xmm2      /* U_R_4 = E_R */
    subsd   208(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    divsd   456(%rsp), %xmm0
    movsd   %xmm0, 496(%rsp)

    /* Store HLLE flux */
    imulq   $40, %r10, %rax
    movsd   464(%rsp), %xmm0
    movsd   %xmm0, (%r11,%rax)
    movsd   472(%rsp), %xmm0
    movsd   %xmm0, 8(%r11,%rax)
    movsd   480(%rsp), %xmm0
    movsd   %xmm0, 16(%r11,%rax)
    movsd   488(%rsp), %xmm0
    movsd   %xmm0, 24(%r11,%rax)
    movsd   496(%rsp), %xmm0
    movsd   %xmm0, 32(%r11,%rax)

.next_face:
    incq    %r10
    jmp     .loop_face

.done:
    /* Epilogue */
    addq    $1024, %rsp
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
.LC0:
    .long 0, 0x3fe00000   /* 0.5 as double */
.LC1:
    .long 0, 0x3ff00000   /* 1.0 as double */

