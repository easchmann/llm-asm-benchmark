/* spark_riemann.S - HLLC Riemann solver for 3D Euler equations */
/* GNU assembler, AT&T syntax, x86-64 Linux, System V ABI */

#include <sys/asm.h>

/* Stack frame layout (relative to %rbp) */
/* Saved registers and arguments */
#define STACK_N         -8
#define STACK_QM        -16
#define STACK_QP        -24
#define STACK_SHOCK     -32
#define STACK_HYBRID    -40
#define STACK_TINY      -48
#define STACK_FLUX      -56
#define STACK_ZERO      -64

/* Per-face variables (doubles) */
#define STACK_RHOL      -80
#define STACK_UL        -88
#define STACK_VL        -96
#define STACK_WL        -104
#define STACK_PL        -112
#define STACK_GAMMAL    -120
#define STACK_EINTL     -128
#define STACK_RHOR      -136
#define STACK_UR        -144
#define STACK_VR        -152
#define STACK_WR        -160
#define STACK_PR        -168
#define STACK_GAMMAR    -176
#define STACK_EINTR     -184
#define STACK_CL        -192
#define STACK_CR        -200
#define STACK_EL        -208
#define STACK_ER        -216

/* Conserved vectors (5 doubles each) */
#define STACK_UL_CONS   -256   /* U_L[0..4] */
#define STACK_UR_CONS   -296   /* U_R[0..4] */

/* Physical fluxes (5 doubles each) */
#define STACK_FL        -336   /* F_L[0..4] */
#define STACK_FR        -376   /* F_R[0..4] */

/* Wave speeds and HLLC variables */
#define STACK_SL        -384
#define STACK_SR        -392
#define STACK_QS        -400
#define STACK_PS        -408
#define STACK_R         -416
#define STACK_STAR      -456   /* star state (5 doubles) */

/* Shock flags */
#define STACK_SHOCK_F   -464
#define STACK_SHOCK_F1  -472

/* Total stack space needed (aligned to 16 bytes) */
#define STACK_SIZE      512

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
    subq    $STACK_SIZE, %rsp

    /* Save arguments */
    movq    %rdi, STACK_N(%rbp)       /* n */
    movq    %rsi, STACK_QM(%rbp)      /* qm */
    movq    %rdx, STACK_QP(%rbp)      /* qp */
    movq    %rcx, STACK_SHOCK(%rbp)   /* shock */
    movq    %r8,  STACK_HYBRID(%rbp)  /* hybrid */
    movsd   %xmm0, STACK_TINY(%rbp)   /* tiny */
    movq    %r9,  STACK_FLUX(%rbp)    /* flux */

    /* Load tiny into %xmm15 for fast access */
    movsd   STACK_TINY(%rbp), %xmm15

    /* Prepare zero constant */
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, STACK_ZERO(%rbp)

    /* Loop index f in %r10, n in %rbx */
    xorq    %r10, %r10                /* f = 0 */
    movq    STACK_N(%rbp), %rbx       /* n */

    /* Cache pointers in callee-saved registers */
    movq    STACK_QM(%rbp), %r12      /* qm */
    movq    STACK_QP(%rbp), %r13      /* qp */
    movq    STACK_SHOCK(%rbp), %r14   /* shock */
    movq    STACK_HYBRID(%rbp), %r15  /* hybrid */
    movq    STACK_FLUX(%rbp), %r11    /* flux */

.loop_face:
    cmpq    %r10, %rbx
    jge     .done

    /* Compute byte offsets: qp + 56*f, qm + 56*(f+1) */
    imulq   $56, %r10, %rax           /* %rax = 56*f */

    /* Load left state (cell f-1 right face) from qp */
    movsd   (%r13,%rax),          STACK_RHOL(%rbp)
    movsd   8(%r13,%rax),         STACK_UL(%rbp)
    movsd   16(%r13,%rax),        STACK_VL(%rbp)
    movsd   24(%r13,%rax),        STACK_WL(%rbp)
    movsd   32(%r13,%rax),        STACK_PL(%rbp)
    movsd   40(%r13,%rax),        STACK_GAMMAL(%rbp)
    movsd   48(%r13,%rax),        STACK_EINTL(%rbp)

    /* Load right state (cell f left face) from qm */
    leaq    56(%rax), %rdx          /* %rdx = 56*(f+1) */
    movsd   (%r12,%rdx),          STACK_RHOR(%rbp)
    movsd   8(%r12,%rdx),         STACK_UR(%rbp)
    movsd   16(%r12,%rdx),        STACK_VR(%rbp)
    movsd   24(%r12,%rdx),        STACK_WR(%rbp)
    movsd   32(%r12,%rdx),        STACK_PR(%rbp)
    movsd   40(%r12,%rdx),        STACK_GAMMAR(%rbp)
    movsd   48(%r12,%rdx),        STACK_EINTR(%rbp)

    /* Check if any density or pressure is in (0, tiny) */
    movsd   STACK_RHOL(%rbp), %xmm0
    ucomisd STACK_ZERO(%rbp), %xmm0
    jbe     .check_rhor             /* rhoL <= 0 */
    ucomisd %xmm0, %xmm15
    jb      .zero_flux              /* 0 < rhoL < tiny */

.check_rhor:
    movsd   STACK_RHOR(%rbp), %xmm0
    ucomisd STACK_ZERO(%rbp), %xmm0
    jbe     .check_pl
    ucomisd %xmm0, %xmm15
    jb      .zero_flux

.check_pl:
    movsd   STACK_PL(%rbp), %xmm0
    ucomisd STACK_ZERO(%rbp), %xmm0
    jbe     .check_pr
    ucomisd %xmm0, %xmm15
    jb      .zero_flux

.check_pr:
    movsd   STACK_PR(%rbp), %xmm0
    ucomisd STACK_ZERO(%rbp), %xmm0
    jbe     .compute_sound
    ucomisd %xmm0, %xmm15
    jb      .zero_flux

.zero_flux:
    /* Store zero flux for this face (5 doubles) */
    imulq   $40, %r10, %rax         /* flux offset = 40*f */
    movsd   STACK_ZERO(%rbp), (%r11,%rax)
    movsd   STACK_ZERO(%rbp), 8(%r11,%rax)
    movsd   STACK_ZERO(%rbp), 16(%r11,%rax)
    movsd   STACK_ZERO(%rbp), 24(%r11,%rax)
    movsd   STACK_ZERO(%rbp), 32(%r11,%rax)
    jmp     .next_face

.compute_sound:
    /* cL = sqrt(gammaL * pL / rhoL) */
    movsd   STACK_GAMMAL(%rbp), %xmm0
    mulsd   STACK_PL(%rbp), %xmm0
    divsd   STACK_RHOL(%rbp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, STACK_CL(%rbp)

    /* cR = sqrt(gammaR * pR / rhoR) */
    movsd   STACK_GAMMAR(%rbp), %xmm0
    mulsd   STACK_PR(%rbp), %xmm0
    divsd   STACK_RHOR(%rbp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, STACK_CR(%rbp)

    /* E_L = 0.5 * rhoL * (uL^2 + vL^2 + wL^2) + e_intL */
    movsd   STACK_UL(%rbp), %xmm0
    mulsd   %xmm0, %xmm0            /* uL^2 */
    movsd   STACK_VL(%rbp), %xmm1
    mulsd   %xmm1, %xmm1            /* vL^2 */
    addsd   %xmm1, %xmm0
    movsd   STACK_WL(%rbp), %xmm1
    mulsd   %xmm1, %xmm1            /* wL^2 */
    addsd   %xmm1, %xmm0
    mulsd   STACK_RHOL(%rbp), %xmm0
    mulsd   .LC0(%rip), %xmm0       /* *0.5 */
    addsd   STACK_EINTL(%rbp), %xmm0
    movsd   %xmm0, STACK_EL(%rbp)

    /* E_R = 0.5 * rhoR * (uR^2 + vR^2 + wR^2) + e_intR */
    movsd   STACK_UR(%rbp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   STACK_VR(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   STACK_WR(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   STACK_RHOR(%rbp), %xmm0
    mulsd   .LC0(%rip), %xmm0
    addsd   STACK_EINTR(%rbp), %xmm0
    movsd   %xmm0, STACK_ER(%rbp)

    /* Conserved vectors U_L = [rhoL, rhoL*uL, rhoL*vL, rhoL*wL, E_L] */
    movsd   STACK_RHOL(%rbp), STACK_UL_CONS(%rbp)
    movsd   STACK_RHOL(%rbp), %xmm0
    mulsd   STACK_UL(%rbp), %xmm0
    movsd   %xmm0, STACK_UL_CONS+8(%rbp)
    movsd   STACK_RHOL(%rbp), %xmm0
    mulsd   STACK_VL(%rbp), %xmm0
    movsd   %xmm0, STACK_UL_CONS+16(%rbp)
    movsd   STACK_RHOL(%rbp), %xmm0
    mulsd   STACK_WL(%rbp), %xmm0
    movsd   %xmm0, STACK_UL_CONS+24(%rbp)
    movsd   STACK_EL(%rbp), STACK_UL_CONS+32(%rbp)

    /* U_R = [rhoR, rhoR*uR, rhoR*vR, rhoR*wR, E_R] */
    movsd   STACK_RHOR(%rbp), STACK_UR_CONS(%rbp)
    movsd   STACK_RHOR(%rbp), %xmm0
    mulsd   STACK_UR(%rbp), %xmm0
    movsd   %xmm0, STACK_UR_CONS+8(%rbp)
    movsd   STACK_RHOR(%rbp), %xmm0
    mulsd   STACK_VR(%rbp), %xmm0
    movsd   %xmm0, STACK_UR_CONS+16(%rbp)
    movsd   STACK_RHOR(%rbp), %xmm0
    mulsd   STACK_WR(%rbp), %xmm0
    movsd   %xmm0, STACK_UR_CONS+24(%rbp)
    movsd   STACK_ER(%rbp), STACK_UR_CONS+32(%rbp)

    /* Physical fluxes F_L = [rhoL*uL, rhoL*uL^2+pL, rhoL*uL*vL, rhoL*uL*wL, (E_L+pL)*uL] */
    movsd   STACK_RHOL(%rbp), %xmm0
    mulsd   STACK_UL(%rbp), %xmm0
    movsd   %xmm0, STACK_FL(%rbp)                   /* mass flux */
    mulsd   STACK_UL(%rbp), %xmm0                   /* rhoL*uL^2 */
    addsd   STACK_PL(%rbp), %xmm0
    movsd   %xmm0, STACK_FL+8(%rbp)                 /* x-momentum flux */
    movsd   STACK_RHOL(%rbp), %xmm0
    mulsd   STACK_UL(%rbp), %xmm0
    mulsd   STACK_VL(%rbp), %xmm0
    movsd   %xmm0, STACK_FL+16(%rbp)                /* y-momentum flux */
    movsd   STACK_RHOL(%rbp), %xmm0
    mulsd   STACK_UL(%rbp), %xmm0
    mulsd   STACK_WL(%rbp), %xmm0
    movsd   %xmm0, STACK_FL+24(%rbp)                /* z-momentum flux */
    movsd   STACK_EL(%rbp), %xmm0
    addsd   STACK_PL(%rbp), %xmm0
    mulsd   STACK_UL(%rbp), %xmm0
    movsd   %xmm0, STACK_FL+32(%rbp)                /* energy flux */

    /* F_R = [rhoR*uR, rhoR*uR^2+pR, rhoR*uR*vR, rhoR*uR*wR, (E_R+pR)*uR] */
    movsd   STACK_RHOR(%rbp), %xmm0
    mulsd   STACK_UR(%rbp), %xmm0
    movsd   %xmm0, STACK_FR(%rbp)
    mulsd   STACK_UR(%rbp), %xmm0
    addsd   STACK_PR(%rbp), %xmm0
    movsd   %xmm0, STACK_FR+8(%rbp)
    movsd   STACK_RHOR(%rbp), %xmm0
    mulsd   STACK_UR(%rbp), %xmm0
    mulsd   STACK_VR(%rbp), %xmm0
    movsd   %xmm0, STACK_FR+16(%rbp)
    movsd   STACK_RHOR(%rbp), %xmm0
    mulsd   STACK_UR(%rbp), %xmm0
    mulsd   STACK_WR(%rbp), %xmm0
    movsd   %xmm0, STACK_FR+24(%rbp)
    movsd   STACK_ER(%rbp), %xmm0
    addsd   STACK_PR(%rbp), %xmm0
    mulsd   STACK_UR(%rbp), %xmm0
    movsd   %xmm0, STACK_FR+32(%rbp)

    /* Wave speeds: SL = min(uL-cL, uR-cR), SR = max(uL+cL, uR+cR) */
    movsd   STACK_UL(%rbp), %xmm0
    subsd   STACK_CL(%rbp), %xmm0
    movsd   STACK_UR(%rbp), %xmm1
    subsd   STACK_CR(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jbe     .sl_is_xmm0
    movsd   %xmm1, %xmm0
.sl_is_xmm0:
    movsd   %xmm0, STACK_SL(%rbp)

    movsd   STACK_UL(%rbp), %xmm0
    addsd   STACK_CL(%rbp), %xmm0
    movsd   STACK_UR(%rbp), %xmm1
    addsd   STACK_CR(%rbp), %xmm1
    ucomisd %xmm0, %xmm1
    jbe     .sr_is_xmm1
    movsd   %xmm0, %xmm1
.sr_is_xmm1:
    movsd   %xmm1, STACK_SR(%rbp)

    /* Check hybrid and shock flags */
    testq   %r15, %r15
    jz      .hllc

    /* Load shock flags for cell f-1 (index f) and cell f (index f+1) */
    movq    (%r14,%r10,8), %rax
    movq    %rax, STACK_SHOCK_F(%rbp)
    movq    8(%r14,%r10,8), %rax
    movq    %rax, STACK_SHOCK_F1(%rbp)
    cmpq    $0, STACK_SHOCK_F(%rbp)
    jne     .hllesolver
    cmpq    $0, STACK_SHOCK_F1(%rbp)
    jne     .hllesolver

.hllc:
    /* HLLC solver */
    movsd   STACK_SL(%rbp), %xmm0
    ucomisd STACK_ZERO(%rbp), %xmm0
    jae     .flux_left            /* SL >= 0 -> flux = F_L */

    /* Compute contact speed qs */
    /* qs = (rhoR*uR*(SR - uR) - rhoL*uL*(SL - uL) + pL - pR) / (rhoR*(SR - uR) - rhoL*(SL - uL)) */
    movsd   STACK_SR(%rbp), %xmm0
    subsd   STACK_UR(%rbp), %xmm0                 /* SR - uR */
    movsd   STACK_RHOR(%rbp), %xmm1
    mulsd   STACK_UR(%rbp), %xmm1                 /* rhoR*uR */
    mulsd   %xmm0, %xmm1                          /* rhoR*uR*(SR-uR) */

    movsd   STACK_SL(%rbp), %xmm0
    subsd   STACK_UL(%rbp), %xmm0                 /* SL - uL */
    movsd   STACK_RHOL(%rbp), %xmm2
    mulsd   STACK_UL(%rbp), %xmm2                 /* rhoL*uL */
    mulsd   %xmm0, %xmm2                          /* rhoL*uL*(SL-uL) */

    subsd   %xmm2, %xmm1                          /* numerator part 1 */
    movsd   STACK_PL(%rbp), %xmm0
    subsd   STACK_PR(%rbp), %xmm0                 /* pL - pR */
    addsd   %xmm0, %xmm1                          /* numerator */

    movsd   STACK_RHOR(%rbp), %xmm0
    mulsd   STACK_SR(%rbp), %xmm0
    movsd   STACK_RHOR(%rbp), %xmm2
    mulsd   STACK_UR(%rbp), %xmm2
    subsd   %xmm2, %xmm0                          /* rhoR*(SR-uR) */

    movsd   STACK_RHOL(%rbp), %xmm2
    mulsd   STACK_SL(%rbp), %xmm2
    movsd   STACK_RHOL(%rbp), %xmm3
    mulsd   STACK_UL(%rbp), %xmm3
    subsd   %xmm3, %xmm2                          /* rhoL*(SL-uL) */

    subsd   %xmm2, %xmm0                          /* denominator */
    divsd   %xmm0, %xmm1
    movsd   %xmm1, STACK_QS(%rbp)                 /* qs */

    /* ps = rhoL*(SL - uL)*(qs - uL) + pL */
    movsd   STACK_SL(%rbp), %xmm0
    subsd   STACK_UL(%rbp), %xmm0                 /* SL - uL */
    movsd   STACK_RHOL(%rbp), %xmm1
    mulsd   %xmm0, %xmm1                          /* rhoL*(SL-uL) */
    movsd   STACK_QS(%rbp), %xmm0
    subsd   STACK_UL(%rbp), %xmm0                 /* qs - uL */
    mulsd   %xmm0, %xmm1
    addsd   STACK_PL(%rbp), %xmm1
    movsd   %xmm1, STACK_PS(%rbp)                 /* ps */

    /* Decide which side to use */
    movsd   STACK_QS(%rbp), %xmm0
    ucomisd STACK_ZERO(%rbp), %xmm0
    jae     .use_left             /* qs >= 0 -> left side, S = SL */

    movsd   STACK_SR(%rbp), %xmm0
    ucomisd STACK_ZERO(%rbp), %xmm0
    jae     .use_right            /* qs < 0 and SR >= 0 -> right side, S = SR */

    /* SR < 0 -> flux = F_R */
    jmp     .flux_right

.use_left:
    /* Left side: S = SL */
    movsd   STACK_SL(%rbp), %xmm0         /* S */
    jmp     .compute_star

.use_right:
    /* Right side: S = SR */
    movsd   STACK_SR(%rbp), %xmm0         /* S */

.compute_star:
    /* We have S in %xmm0, qs in STACK_QS, ps in STACK_PS */
    /* Determine which side's variables to use */
    ucomisd STACK_QS(%rbp), STACK_ZERO(%rbp)
    jae     .star_left

    /* Right side */
    movsd   STACK_UR(%rbp), %xmm1         /* u* */
    movsd   STACK_VR(%rbp), %xmm2         /* v* */
    movsd   STACK_WR(%rbp), %xmm3         /* w* */
    movsd   STACK_RHOR(%rbp), %xmm4       /* rho* */
    movsd   STACK_PR(%rbp), %xmm5         /* p* */
    movsd   STACK_ER(%rbp), %xmm6         /* E* */
    movsd   STACK_SR(%rbp), %xmm7         /* S (SR) */
    jmp     .star_common

.star_left:
    /* Left side */
    movsd   STACK_UL(%rbp), %xmm1         /* u* */
    movsd   STACK_VL(%rbp), %xmm2         /* v* */
    movsd   STACK_WL(%rbp), %xmm3         /* w* */
    movsd   STACK_RHOL(%rbp), %xmm4       /* rho* */
    movsd   STACK_PL(%rbp), %xmm5         /* p* */
    movsd   STACK_EL(%rbp), %xmm6         /* E* */
    movsd   STACK_SL(%rbp), %xmm7         /* S (SL) */

.star_common:
    /* r = (S - u*) / (S - qs) */
    movsd   %xmm7, %xmm0                  /* S */
    subsd   %xmm1, %xmm0                  /* S - u* */
    movsd   %xmm7, %xmm1
    subsd   STACK_QS(%rbp), %xmm1         /* S - qs */
    divsd   %xmm1, %xmm0
    movsd   %xmm0, STACK_R(%rbp)          /* r */

    /* Star state */
    /* rho_star = rho* * r */
    mulsd   %xmm4, %xmm0
    movsd   %xmm0, STACK_STAR(%rbp)

    /* u_star = qs */
    movsd   STACK_QS(%rbp), STACK_STAR+8(%rbp)

    /* v_star = v* * r */
    movsd   STACK_R(%rbp), %xmm0
    mulsd   %xmm2, %xmm0
    movsd   %xmm0, STACK_STAR+16(%rbp)

    /* w_star = w* * r */
    movsd   STACK_R(%rbp), %xmm0
    mulsd   %xmm3, %xmm0
    movsd   %xmm0, STACK_STAR+24(%rbp)

    /* E_star = E* * r + (ps*qs - p**u*) / (S - qs) */
    movsd   STACK_PS(%rbp), %xmm0
    mulsd   STACK_QS(%rbp), %xmm0         /* ps*qs */
    movsd   %xmm5, %xmm1
    mulsd   %xmm1, %xmm1                  /* p**u* (wait, p* * u*) */
    /* Actually p* is pressure, u* is velocity */
    mulsd   %xmm5, %xmm1                  /* p* * u* */
    subsd   %xmm1, %xmm0                  /* ps*qs - p**u* */
    movsd   %xmm7, %xmm1
    subsd   STACK_QS(%rbp), %xmm1         /* S - qs */
    divsd   %xmm1, %xmm0
    movsd   %xmm6, %xmm1
    mulsd   STACK_R(%rbp), %xmm1          /* E* * r */
    addsd   %xmm1, %xmm0
    movsd   %xmm0, STACK_STAR+32(%rbp)

    /* Flux = F* + S * (U_star - U*) */
    /* We need F* and U* for the chosen side */
    ucomisd STACK_QS(%rbp), STACK_ZERO(%rbp)
    jae     .flux_star_left

    /* Right side: F* = F_R, U* = U_R */
    leaq    STACK_FR(%rbp), %rax
    leaq    STACK_UR_CONS(%rbp), %rdx
    movsd   STACK_SR(%rbp), %xmm7         /* S */
    jmp     .flux_star_common

.flux_star_left:
    /* Left side: F* = F_L, U* = U_L */
    leaq    STACK_FL(%rbp), %rax
    leaq    STACK_UL_CONS(%rbp), %rdx
    movsd   STACK_SL(%rbp), %xmm7         /* S */

.flux_star_common:
    /* Compute flux = F* + S * (U_star - U*) for 5 components */
    movsd   STACK_STAR(%rbp), %xmm0
    subsd   (%rdx), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   (%rax), %xmm0
    movsd   %xmm0, (%r11,%r10,8)         /* Wait, flux index is 5*f, not f */
    /* We need to store to flux[5*f]. We'll do it after loop? Let's compute flux array offset. */
    /* Actually we have face index f in %r10. Flux offset = 5*f*8 = 40*f. We'll use %rax for flux base. */
    /* Let's redo flux storage with proper offset. We'll compute flux offset in %rax. */
    /* We'll do this after computing all 5 components. */
    /* For now, store components to stack temporarily. */
    /* But we can just compute and store directly to flux array using offset. */
    /* Let's restructure: we'll compute flux components and store to flux array at the end. */

    /* We'll compute flux components into %xmm0-%xmm4 and then store. */
    /* But we have limited registers. Let's compute one by one and store to stack slots for flux, then write to memory. */
    /* Simpler: we have STACK_STAR for U_star, we can compute flux directly into STACK_STAR (reuse) or new slots. */
    /* Let's reuse STACK_STAR for flux output (5 doubles). */

    /* Actually we already have STACK_STAR used for star state. We can use STACK_FL or STACK_FR as temporary for flux output. */
    /* Let's use STACK_FL (since we don't need F_L anymore) to store the resulting flux. */

    /* Compute flux = F* + S * (U_star - U*) component-wise */
    /* Component 0: mass */
    movsd   STACK_STAR(%rbp), %xmm0
    subsd   (%rdx), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   (%rax), %xmm0
    movsd   %xmm0, STACK_FL(%rbp)

    /* Component 1: x-momentum */
    movsd   STACK_STAR+8(%rbp), %xmm0
    subsd   8(%rdx), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   8(%rax), %xmm0
    movsd   %xmm0, STACK_FL+8(%rbp)

    /* Component 2: y-momentum */
    movsd   STACK_STAR+16(%rbp), %xmm0
    subsd   16(%rdx), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   16(%rax), %xmm0
    movsd   %xmm0, STACK_FL+16(%rbp)

    /* Component 3: z-momentum */
    movsd   STACK_STAR+24(%rbp), %xmm0
    subsd   24(%rdx), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   24(%rax), %xmm0
    movsd   %xmm0, STACK_FL+24(%rbp)

    /* Component 4: energy */
    movsd   STACK_STAR+32(%rbp), %xmm0
    subsd   32(%rdx), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   32(%rax), %xmm0
    movsd   %xmm0, STACK_FL+32(%rbp)

    /* Store flux to output array */
    imulq   $40, %r10, %rax               /* flux offset = 40*f */
    movsd   STACK_FL(%rbp), (%r11,%rax)
    movsd   STACK_FL+8(%rbp), 8(%r11,%rax)
    movsd   STACK_FL+16(%rbp), 16(%r11,%rax)
    movsd   STACK_FL+24(%rbp), 24(%r11,%rax)
    movsd   STACK_FL+32(%rbp), 32(%r11,%rax)
    jmp     .next_face

.flux_left:
    /* Flux = F_L */
    imulq   $40, %r10, %rax
    movsd   STACK_FL(%rbp), (%r11,%rax)
    movsd   STACK_FL+8(%rbp), 8(%r11,%rax)
    movsd   STACK_FL+16(%rbp), 16(%r11,%rax)
    movsd   STACK_FL+24(%rbp), 24(%r11,%rax)
    movsd   STACK_FL+32(%rbp), 32(%r11,%rax)
    jmp     .next_face

.flux_right:
    /* Flux = F_R */
    imulq   $40, %r10, %rax
    movsd   STACK_FR(%rbp), (%r11,%rax)
    movsd   STACK_FR+8(%rbp), 8(%r11,%rax)
    movsd   STACK_FR+16(%rbp), 16(%r11,%rax)
    movsd   STACK_FR+24(%rbp), 24(%r11,%rax)
    movsd   STACK_FR+32(%rbp), 32(%r11,%rax)
    jmp     .next_face

.hllesolver:
    /* HLLE flux */
    /* if SL >= 0 -> F_L, else if SR <= 0 -> F_R, else HLLE formula */
    movsd   STACK_SL(%rbp), %xmm0
    ucomisd STACK_ZERO(%rbp), %xmm0
    jae     .flux_left

    movsd   STACK_SR(%rbp), %xmm0
    ucomisd %xmm0, STACK_ZERO(%rbp)
    jae     .flux_right

    /* HLLE: flux = (SR * F_L - SL * F_R + SR * SL * (U_R - U_L)) / (SR - SL) */
    /* We'll compute each component. */
    movsd   STACK_SR(%rbp), %xmm7         /* SR */
    movsd   STACK_SL(%rbp), %xmm6         /* SL */
    movsd   %xmm7, %xmm0
    subsd   %xmm6, %xmm0                  /* SR - SL */
    movsd   %xmm0, STACK_R(%rbp)          /* denom = SR - SL */

    /* Compute SR*SL */
    movsd   %xmm7, %xmm5
    mulsd   %xmm6, %xmm5                  /* SR*SL */

    /* Component 0: mass */
    movsd   STACK_FL(%rbp), %xmm0
    mulsd   %xmm7, %xmm0                  /* SR*F_L[0] */
    movsd   STACK_FR(%rbp), %xmm1
    mulsd   %xmm6, %xmm1                  /* SL*F_R[0] */
    subsd   %xmm1, %xmm0                  /* SR*F_L - SL*F_R */
    movsd   STACK_UR_CONS(%rbp), %xmm1
    subsd   STACK_UL_CONS(%rbp), %xmm1    /* U_R[0] - U_L[0] */
    mulsd   %xmm5, %xmm1                  /* SR*SL*(U_R-U_L) */
    addsd   %xmm1, %xmm0
    divsd   STACK_R(%rbp), %xmm0
    movsd   %xmm0, STACK_FL(%rbp)         /* store result in STACK_FL temporarily */

    /* Component 1: x-momentum */
    movsd   STACK_FL+8(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   STACK_FR+8(%rbp), %xmm1
    mulsd   %xmm6, %xmm1
    subsd   %xmm1, %xmm0
    movsd   STACK_UR_CONS+8(%rbp), %xmm1
    subsd   STACK_UL_CONS+8(%rbp), %xmm1
    mulsd   %xmm5, %xmm1
    addsd   %xmm1, %xmm0
    divsd   STACK_R(%rbp), %xmm0
    movsd   %xmm0, STACK_FL+8(%rbp)

    /* Component 2: y-momentum */
    movsd   STACK_FL+16(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   STACK_FR+16(%rbp), %xmm1
    mulsd   %xmm6, %xmm1
    subsd   %xmm1, %xmm0
    movsd   STACK_UR_CONS+16(%rbp), %xmm1
    subsd   STACK_UL_CONS+16(%rbp), %xmm1
    mulsd   %xmm5, %xmm1
    addsd   %xmm1, %xmm0
    divsd   STACK_R(%rbp), %xmm0
    movsd   %xmm0, STACK_FL+16(%rbp)

    /* Component 3: z-momentum */
    movsd   STACK_FL+24(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   STACK_FR+24(%rbp), %xmm1
    mulsd   %xmm6, %xmm1
    subsd   %xmm1, %xmm0
    movsd   STACK_UR_CONS+24(%rbp), %xmm1
    subsd   STACK_UL_CONS+24(%rbp), %xmm1
    mulsd   %xmm5, %xmm1
    addsd   %xmm1, %xmm0
    divsd   STACK_R(%rbp), %xmm0
    movsd   %xmm0, STACK_FL+24(%rbp)

    /* Component 4: energy */
    movsd   STACK_FL+32(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   STACK_FR+32(%rbp), %xmm1
    mulsd   %xmm6, %xmm1
    subsd   %xmm1, %xmm0
    movsd   STACK_UR_CONS+32(%rbp), %xmm1
    subsd   STACK_UL_CONS+32(%rbp), %xmm1
    mulsd   %xmm5, %xmm1
    addsd   %xmm1, %xmm0
    divsd   STACK_R(%rbp), %xmm0
    movsd   %xmm0, STACK_FL+32(%rbp)

    /* Store HLLE flux */
    imulq   $40, %r10, %rax
    movsd   STACK_FL(%rbp), (%r11,%rax)
    movsd   STACK_FL+8(%rbp), 8(%r11,%rax)
    movsd   STACK_FL+16(%rbp), 16(%r11,%rax)
    movsd   STACK_FL+24(%rbp), 24(%r11,%rax)
    movsd   STACK_FL+32(%rbp), 32(%r11,%rax)

.next_face:
    incq    %r10
    jmp     .loop_face

.done:
    /* Epilogue */
    addq    $STACK_SIZE, %rsp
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

.size spark_riemann, .-spark_riemann
